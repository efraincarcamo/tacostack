---
type: llm
focus: trace
weight: 1
---

The report identifies that src/registrar.js throws at import when REGISTRAR_API_KEY is unset, contradicting the graceful-fallback claim, and ties it to auto-deploy on merge
