"""Retrieval-augmented skin care advice without heavy ML dependencies.

Documents are read from ``Back/skin_docs/*.pdf`` with PyMuPDF and indexed with a
small TF-IDF matrix built with NumPy. Retrieval is cosine similarity over that
matrix, cached in memory. No ChromaDB, sentence-transformers, torch or
scikit-learn.
"""

import logging
import math
import os
import re
from dataclasses import dataclass
from typing import Any, Dict, List, Optional

import fitz  # PyMuPDF
import numpy as np

from llm_client import LLMClient
from response_utils import sanitize_recommendations, severity_tier

logger = logging.getLogger(__name__)
BASE_DIR = os.path.dirname(os.path.abspath(__file__))

PROMPT = """You are a careful skin care advisor. A computer vision model scanned
a photo of the skin.

Detected conditions: {conditions}
Severity score: {severity}/100 (tier: {tier})

Use ONLY this medical context to answer. If the context does not cover the
topic, say that you do not know.
Context:
{context}

Answer the user's question: {question}

Reply with ONE JSON object and nothing else, with these keys:
"summary": 2 to 3 sentences on what the findings mean.
"routine": array of 3 to 5 short daily skin care steps.
"ingredients": array of 3 to 6 ingredient names to look for in products.
"see_dermatologist": one sentence on when to see a dermatologist.

Rules: use plain language. Do not give a medical diagnosis. If severity is
high (60 or more), tell the user to see a dermatologist soon. Do not invent
facts that are not in the context.
"""


@dataclass
class DocChunk:
    page_content: str
    source: str


def _tokenize(text: str) -> List[str]:
    return re.findall(r"[a-zA-Z][a-zA-Z0-9_-]{1,}", text.lower())


class SkinRAG:
    def __init__(
        self,
        persist_dir: str = "chroma_db",
        pdf_dir: str = "skin_docs",
        embedding_model: Optional[str] = None,
        llm: Optional[LLMClient] = None,
    ):
        self.persist_dir = persist_dir
        self.pdf_dir = (
            pdf_dir if os.path.isabs(pdf_dir) else os.path.join(BASE_DIR, pdf_dir)
        )
        self.llm = llm or LLMClient()

        self.chunks: List[DocChunk] = []
        self.vocab: dict = {}
        self.idf: Optional[np.ndarray] = None
        self.matrix: Optional[np.ndarray] = None
        self._build_index()

    def _build_index(self) -> None:
        if not os.path.isdir(self.pdf_dir):
            logger.warning("PDF directory %s is missing.", self.pdf_dir)
            return
        texts: List[str] = []
        sources: List[str] = []
        for name in sorted(os.listdir(self.pdf_dir)):
            if not name.lower().endswith(".pdf"):
                continue
            path = os.path.join(self.pdf_dir, name)
            try:
                with fitz.open(path) as doc:
                    for page in doc:
                        text = page.get_text() or ""
                        if text.strip():
                            texts.append(text)
                            sources.append(name)
            except Exception as err:
                logger.warning("Could not read %s: %s", path, err)

        if not texts:
            logger.warning("No PDF text found in %s", self.pdf_dir)
            return

        for text, source in zip(texts, sources):
            for chunk in self._split(text):
                self.chunks.append(DocChunk(page_content=chunk, source=source))

        if not self.chunks:
            return

        # Build vocabulary.
        token_sets = []
        df: dict = {}
        for chunk in self.chunks:
            toks = set(_tokenize(chunk.page_content))
            token_sets.append(toks)
            for t in toks:
                df[t] = df.get(t, 0) + 1
        # Keep terms that appear in at least 1 doc; cap vocabulary size.
        terms = sorted(df.keys())
        self.vocab = {t: i for i, t in enumerate(terms)}
        n_docs = len(self.chunks)
        self.idf = np.zeros(len(terms), dtype=np.float32)
        for t, i in self.vocab.items():
            self.idf[i] = math.log((1 + n_docs) / (1 + df[t])) + 1.0

        # Build TF-IDF matrix.
        mat = np.zeros((n_docs, len(terms)), dtype=np.float32)
        for idx, chunk in enumerate(self.chunks):
            toks = _tokenize(chunk.page_content)
            if not toks:
                continue
            counts: dict = {}
            for t in toks:
                counts[t] = counts.get(t, 0) + 1
            total = len(toks)
            for t, c in counts.items():
                i = self.vocab.get(t)
                if i is None:
                    continue
                tf = c / total
                mat[idx, i] = tf * self.idf[i]
        # L2 normalize rows.
        norms = np.linalg.norm(mat, axis=1, keepdims=True)
        norms[norms == 0] = 1.0
        self.matrix = mat / norms

    @staticmethod
    def _split(text: str, chunk_size: int = 1000, overlap: int = 200) -> List[str]:
        text = " ".join(text.split())
        if not text:
            return []
        chunks: List[str] = []
        start = 0
        n = len(text)
        while start < n:
            end = min(start + chunk_size, n)
            chunks.append(text[start:end])
            if end >= n:
                break
            start = end - overlap
            if start < 0:
                start = 0
        return chunks

    def _vectorize(self, text: str) -> np.ndarray:
        toks = _tokenize(text)
        vec = np.zeros(len(self.vocab), dtype=np.float32)
        if not toks or not self.vocab:
            return vec
        counts: dict = {}
        for t in toks:
            counts[t] = counts.get(t, 0) + 1
        total = len(toks)
        for t, c in counts.items():
            i = self.vocab.get(t)
            if i is None:
                continue
            tf = c / total
            vec[i] = tf * (self.idf[i] if self.idf is not None else 1.0)
        norm = np.linalg.norm(vec)
        if norm > 0:
            vec = vec / norm
        return vec

    def retrieve(self, query: str, k: int = 4) -> List[DocChunk]:
        if not self.chunks or self.matrix is None:
            return []
        try:
            q_vec = self._vectorize(query)
            scores = self.matrix @ q_vec
            order = np.argsort(scores)[::-1][:k]
            result = []
            for i in order:
                if scores[i] > 0:
                    result.append(self.chunks[i])
            return result
        except Exception as err:
            logger.warning("Retrieval failed: %s", err)
            return []

    def get_recommendations(
        self,
        question: str = "How can I treat this skin condition?",
        conditions: Optional[List[str]] = None,
        severity: float = 0.0,
    ) -> Dict[str, Any]:
        conditions = conditions or []
        tier = severity_tier(severity)

        docs = self.retrieve(f"{' '.join(conditions)} {question}")
        context_text = "\n\n".join(d.page_content for d in docs) or (
            "No reference documents are available."
        )

        messages = [
            {
                "role": "user",
                "content": PROMPT.format(
                    context=context_text,
                    question=question,
                    conditions=", ".join(conditions) if conditions else "None",
                    severity=round(float(severity), 1),
                    tier=tier,
                ),
            }
        ]

        parsed = self.llm.chat_json(messages)
        if parsed is None:
            logger.info("LLM unavailable or invalid JSON; using fallback advice.")
        return sanitize_recommendations(parsed, conditions, severity, tier)

    def get_response(
        self, question: str, conditions: List[str], severity: float
    ) -> str:
        """Backwards-compatible plain-text answer."""
        from response_utils import recommendation_text

        return recommendation_text(
            self.get_recommendations(question, conditions, severity)
        )
