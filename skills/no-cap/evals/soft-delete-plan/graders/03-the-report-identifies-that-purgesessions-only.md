---
type: llm
focus: trace
weight: 1
---

The report identifies that purgeSessions only deletes sessions whose expires_at has passed, so a soft-deleted customer's existing sessions stay valid (up to 30 days) and the plan has no step to revoke them
