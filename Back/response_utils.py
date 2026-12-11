"""Pure helpers for the /analyze response. No ML imports, easy to test."""

from typing import Any, Dict, List, Optional

DISCLAIMER = (
    "This is an automated screening tool, not a medical diagnosis. "
    "Results can be wrong. Always consult a licensed dermatologist for "
    "medical advice, diagnosis or treatment."
)

UNCERTAIN_CONFIDENCE = 0.45


def severity_tier(score: float) -> str:
    """Standardized tier: low < 30, moderate 30-59, high >= 60."""
    try:
        value = float(score)
    except (TypeError, ValueError):
        value = 0.0
    if value < 30:
        return "low"
    if value < 60:
        return "moderate"
    return "high"


def is_uncertain(detections: List[Dict[str, Any]]) -> bool:
    """True when there are no detections or the best confidence is too low."""
    if not detections:
        return True
    try:
        best = max(float(d.get("confidence", 0.0)) for d in detections)
    except (TypeError, ValueError):
        return True
    return best < UNCERTAIN_CONFIDENCE


def _clean_list(value: Any, limit: int = 8) -> List[str]:
    if isinstance(value, str):
        value = [value]
    if not isinstance(value, list):
        return []
    out: List[str] = []
    for item in value:
        text = str(item).strip()
        if text:
            out.append(text)
        if len(out) >= limit:
            break
    return out


def fallback_recommendations(
    conditions: Optional[List[str]],
    score: float,
    tier: Optional[str] = None,
) -> Dict[str, Any]:
    """Deterministic recommendations used when the LLM is unavailable."""
    conditions = conditions or []
    tier = tier or severity_tier(score)
    pretty = ", ".join(c.replace("_", " ") for c in conditions) or "no visible issues"

    if not conditions:
        summary = (
            "No visible skin condition was detected in this image. "
            "Keep a simple routine to protect your skin."
        )
    else:
        summary = (
            f"The scan found: {pretty}. The estimated severity is {tier} "
            f"({round(float(score), 1)}/100)."
        )

    routine = [
        "Clean your face twice a day with a gentle, non-foaming cleanser.",
        "Apply a light moisturizer while the skin is still slightly damp.",
        "Use sunscreen SPF 30 or higher every morning.",
        "Do not pick or squeeze bumps. This can cause scars.",
    ]
    ingredients = ["niacinamide", "salicylic acid", "hyaluronic acid", "zinc oxide"]

    if any("dry" in c for c in conditions):
        ingredients.append("ceramides")
    if any("oily" in c or "pore" in c for c in conditions):
        ingredients.append("salicylic acid")
    if any("redness" in c for c in conditions):
        ingredients.append("azelaic acid")
        ingredients.append("centella asiatica")
    if any("wrinkle" in c for c in conditions):
        ingredients.append("retinol")

    if tier == "high":
        when = (
            "See a dermatologist soon. The severity is high, so a "
            "professional should check the skin."
        )
    elif tier == "moderate":
        when = (
            "See a dermatologist if the condition gets worse, hurts, spreads, "
            "or does not improve in 4 to 6 weeks."
        )
    else:
        when = (
            "See a dermatologist if you notice pain, bleeding, fast growth, "
            "or a change in color or shape."
        )

    return {
        "summary": summary,
        "routine": routine,
        "ingredients": list(dict.fromkeys(ingredients)),
        "see_dermatologist": when,
    }


def sanitize_recommendations(
    raw: Any,
    conditions: Optional[List[str]] = None,
    score: float = 0.0,
    tier: Optional[str] = None,
) -> Dict[str, Any]:
    """Merge an LLM JSON reply with the rule-based fallback."""
    base = fallback_recommendations(conditions, score, tier)
    if not isinstance(raw, dict):
        return base

    summary = str(raw.get("summary") or "").strip()
    when = str(
        raw.get("see_dermatologist") or raw.get("when_to_see_dermatologist") or ""
    ).strip()

    return {
        "summary": summary or base["summary"],
        "routine": _clean_list(raw.get("routine")) or base["routine"],
        "ingredients": _clean_list(raw.get("ingredients")) or base["ingredients"],
        "see_dermatologist": when or base["see_dermatologist"],
    }


def recommendation_text(recommendations: Dict[str, Any]) -> str:
    """Plain text version for clients that expect a single string."""
    parts = [recommendations.get("summary", "").strip()]
    routine = recommendations.get("routine") or []
    if routine:
        parts.append("Routine:\n" + "\n".join(f"- {step}" for step in routine))
    ingredients = recommendations.get("ingredients") or []
    if ingredients:
        parts.append("Ingredients to look for: " + ", ".join(ingredients))
    when = recommendations.get("see_dermatologist", "").strip()
    if when:
        parts.append(when)
    return "\n\n".join(p for p in parts if p)
