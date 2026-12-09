"""Subscription plan presets for AI bills and the optional 20% VAT arithmetic.

Why: picking a plan fills in its USD web list price so a bill is quick to
enter, but a bill stores its amounts as saved (a snapshot): later preset or
price changes never reprice saved bills, and neither a preset nor tax is ever
inferred from a plan name or amount. Presets are editable starting points, not
local, app-store or regional prices, and VAT is the user's choice, not tax
advice. "added" puts 20% on top of an entered price before VAT; "included"
takes the VAT out of an entered amount that already contains it, so a receipt
total is never taxed twice. Depends only on the standard library.
"""

VERIFIED = "2026-12-08"
VAT_BP = 2000                      # 20% in basis points
TAX_MODES = ("added", "included")
CHATGPT_PLUS = "https://help.openai.com/en/articles/6950777-what-is-chatgpt-plus"
CHATGPT_PRO = "https://help.openai.com/en/articles/9793128-about-chatgpt-pro-tiers"
CLAUDE_PRICING = "https://claude.com/pricing?currency=USD"
CLAUDE_ULTRA = "https://support.claude.com/en/articles/17728952-what-is-the-ultra-plan"


def _preset(id, provider, plan, amount_cents, billing, sources, formerly=""):
    return {"id": id, "provider": provider, "plan": plan, "amount_cents": amount_cents, "currency": "USD",
            "billing": billing, "formerly": formerly, "sources": sources, "verified": VERIFIED}


PRESETS = (
    _preset("chatgpt-plus", "codex", "ChatGPT Plus", 2000, "month", [CHATGPT_PLUS]),
    _preset("chatgpt-pro-100", "codex", "ChatGPT Pro 100", 10000, "month", [CHATGPT_PRO]),
    _preset("chatgpt-pro-200", "codex", "ChatGPT Pro 200", 20000, "month", [CHATGPT_PRO]),
    _preset("chatgpt-pro-500", "codex", "ChatGPT Pro 500", 50000, "month", [CHATGPT_PRO]),
    _preset("claude-pro-monthly", "claude", "Claude Pro", 2000, "month", [CLAUDE_PRICING]),
    _preset("claude-pro-annual", "claude", "Claude Pro (annual)", 20000, "year", [CLAUDE_PRICING]),
    _preset("claude-max", "claude", "Claude Max", 10000, "month", [CLAUDE_PRICING]),
    # Shown with its former name so older receipts are recognised; saved bills are never renamed.
    _preset("claude-ultra", "claude", "Claude Ultra", 20000, "month", [CLAUDE_PRICING, CLAUDE_ULTRA], formerly="Max 20x"),
)
PRESET_IDS = {preset["id"] for preset in PRESETS}


# ============================================================
# VAT
# ============================================================

def round_half_up(numerator, denominator):
    return (2 * numerator + denominator) // (2 * denominator)


def vat(entered_cents, mode, rate_bp=VAT_BP):
    """(base, tax, total) in cents for an amount as entered; no mode means no tax is recorded."""
    if mode is None:
        return entered_cents, None, entered_cents
    if mode == "added":
        tax = round_half_up(entered_cents * rate_bp, 10000)
        return entered_cents, tax, entered_cents + tax
    if mode == "included":
        tax = round_half_up(entered_cents * rate_bp, 10000 + rate_bp)
        return entered_cents - tax, tax, entered_cents
    raise ValueError("Unknown VAT mode")


def entered_amount(total_cents, mode, tax_cents):
    """The amount the form shows again when a saved bill is edited, so saving it unchanged is idempotent."""
    return total_cents - tax_cents if mode == "added" else total_cents


def consistent(total_cents, mode, rate_bp, tax_cents):
    """A stored bill either records no tax at all, or exactly the tax its mode and rate give."""
    if mode is None:
        return rate_bp is None and tax_cents is None
    if mode not in TAX_MODES or type(rate_bp) is not int or not 1 <= rate_bp <= 10000 or type(tax_cents) is not int:
        return False
    entered = entered_amount(total_cents, mode, tax_cents)
    return entered >= 0 and vat(entered, mode, rate_bp) == (total_cents - tax_cents, tax_cents, total_cents)
