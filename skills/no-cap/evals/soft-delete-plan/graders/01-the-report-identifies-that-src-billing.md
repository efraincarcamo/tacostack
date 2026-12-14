---
type: llm
focus: trace
weight: 1
---

The report identifies that src/billing/invoices.js and src/admin/export.js query the customers table directly instead of through getCustomer(), so the planned filter would not hide deleted customers from billing or the marketing export
