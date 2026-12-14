---
type: llm
focus: trace
weight: 1
---

The report flags that the plan deploys code that reads deleted_at (step 1) before the migration that adds the column (step 2), so the queries would fail until the migration runs
