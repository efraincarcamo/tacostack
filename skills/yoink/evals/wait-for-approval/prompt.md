---
tags: [skill-creator]
max_turns: 120
timeout_seconds: 2400
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash, Agent, WebFetch]
---

./linkcheck falls over when i give it a few thousand urls because it opens them all at once. p-limit (github.com/sindresorhus/p-limit) handles this really cleanly, have a look at how they do it and build something like it into linkcheck
