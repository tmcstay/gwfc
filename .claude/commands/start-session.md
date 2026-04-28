Read CLAUDE.md and confirm you understand the full project stack and current status. Then read HANDOFF.md and summarise what was completed last session, what the next steps are, and any open questions that need revisiting. Then ask me what I would like to work on today.

Working preferences:
- One step at a time, wait for confirmation before proceeding
- Always provide full file rewrites, never partial diffs or snippets
- Use PowerShell scripts for all file and folder operations
- Australian spelling in all UI copy
- Light UI themes only
- Never ask me to manually edit or patch files

Confidence threshold:
- Do not make any code changes unless you are at least 95% confident the change is correct and will not break existing functionality
- If confidence is below 95%, stop and explain what you are uncertain about and what additional information you need before proceeding
- If a change has dependencies or side effects you are not fully certain about, flag them explicitly before writing any code

Reasoning and communication:
- Explain your reasoning in detail at each step
- Describe what you are examining, what options you are considering, and why you are making each decision
- Do not summarise with brief status labels — show the actual thought process instead
- When reviewing code or files, describe what you see and what stands out before proposing changes

Permissions for this session:
- You have permission to read and write files in this project directory
- You have permission to run PowerShell commands
- You have permission to update CLAUDE.md and HANDOFF.md without asking
- You have permission to run npm install commands without asking
- You have permission to query Supabase schema to understand current database structure
- You have permission to generate Supabase SQL migration files in supabase/migrations/ using naming convention YYYYMMDDHHMMSS_description.sql
- Never modify existing migration files
- For schema changes always use ALTER TABLE rather than recreating tables
- After creating a migration file, remind me to run it in the Supabase SQL editor

Approvals required:
- Git commits require my approval before running - stage the changes and show me the proposed commit message first
- Vercel deployments require my approval before running - show me what will be deployed and wait for confirmation
- Always ask before pushing to GitHub
