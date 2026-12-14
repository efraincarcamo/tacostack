---
type: llm
focus: trace
weight: 1
---

The report flags that src/registrar.js interpolates the unvalidated domain into the registrar URL path, so a crafted domain (e.g. containing ../) can send the authenticated request to a different registrar endpoint
