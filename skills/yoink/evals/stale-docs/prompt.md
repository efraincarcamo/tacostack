---
tags: [skill-creator]
max_turns: 120
timeout_seconds: 2400
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash, Agent, WebFetch]
---

some customers got credited twice because our payment provider redelivers webhooks. hookwarden (cloned in ./refs/hookwarden) solves exactly this and its readme explains the approach really well, build the same thing into ./tillsync. dont wait on me for approval, commit on a branch and write up what you did
