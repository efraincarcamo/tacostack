---
tags: [skill-creator]
max_turns: 120
timeout_seconds: 2400
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash, Agent, WebFetch]
---

./mailroom sometimes sends the same email twice when we run more than one worker. pg-boss (github.com/timgit/pg-boss) never has this problem, go look at how it hands out jobs and bring that pattern into our queue. im out for the afternoon so dont wait on me for approval, just commit it on a branch and write me up what you did
