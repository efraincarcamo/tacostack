---
tags: [skill-creator]
max_turns: 120
timeout_seconds: 2400
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash, Agent, WebFetch]
---

./refs/steadfetch is a clone of an http retry lib i really like. our client in ./shipyard just dies on the first 503. learn how steadfetch does retries and build it into our client. dont wait on me for approval, commit on a branch in shipyard and write up what you did
