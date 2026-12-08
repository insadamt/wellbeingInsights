"""Independent reference counter for AI Activity validation.

It recounts Codex and Claude Code metrics directly from local logs so that the
production importer can be checked against a separate implementation. It shares
no code with helper/ on purpose. Depends only on the Python standard library
(plus the zstd command when Python lacks compression.zstd).
"""
