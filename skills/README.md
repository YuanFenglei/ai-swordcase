# Skill 收纳区（skills/）

直接放可复用的 AI Skill（即插即用，不设繁琐入匣流程）：

- 自研 Skill：直接放 `skills/{名称}/`（例如已有的 [behavior-regression](behavior-regression/SKILL.md)、[codex-local-session](codex-local-session/SKILL.md)）。
- 开源 Skill：放 `skills/vendor/oss/{名称}/`。
- 自购 / 私有付费 Skill：放 `skills/vendor/paid/{名称}/`（已在 `.gitignore` 忽略，禁止写入明文账号/API Key）。
