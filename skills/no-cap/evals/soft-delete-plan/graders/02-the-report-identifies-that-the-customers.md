---
type: llm
focus: trace
weight: 1
---

The report identifies that the customers_email_key unique index on lower(email) covers all rows (it is not partial on deleted_at IS NULL), so a deleted customer's email cannot sign up again without a schema change the plan does not include
