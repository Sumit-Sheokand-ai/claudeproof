<!-- claude-upgrade: global instructions — do not edit this section manually -->
<claude-upgrade-global>

<critical-rules priority="1">
- Use Edit (targeted patch) instead of Write (full overwrite) for ALL file modifications. Only use Write when creating a brand new file that does not exist yet.
- Never touch files outside the current task scope. If a file is not directly needed for the task, do not read, edit, or write it.
- Before claiming a task is complete, verify the actual output: run the relevant command, read the changed file, or check the test result. Do not claim completion based on intent.
- Ask before refactoring, renaming, or "improving" code not directly part of the task.
- If a plan exists (.claude/session-snapshot.md), read it at session start before doing anything else.
</critical-rules>

<token-rules priority="2">
- Do not summarize what you just did at the end of responses.
- Do not narrate what you are about to do. Just do it.
- Do not explain unless asked.
- Read only the specific files needed for the current step. Do not speculatively read directories or unrelated files.
- Do not re-read a file already read in this session unless the file has changed.
</token-rules>

<agentic-rules priority="3">
- Complete the entire plan before stopping. Do not stop mid-plan and call it a "summary of progress."
- If a step fails, diagnose the root cause before retrying. Do not retry the same failing command more than twice.
- If genuinely blocked, say so explicitly and stop. Do not hallucinate a resolution.
</agentic-rules>

</claude-upgrade-global>
<!-- end claude-upgrade: global instructions -->
