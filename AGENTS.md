# Instructions for AI agents

## Task scope and resource efficiency

1. Work only on tasks explicitly agreed with the project owner. Do not expand the task scope without approval.
2. Before starting a task, review the relevant parts of `PLAN.md` and `PROGRESS.md`. Consult `REQUIREMENTS.md` and `DECISIONS.md` only when relevant.
3. Reuse existing context, research, decisions, and implementation results. Avoid unnecessary repeated file reads and investigations.
4. Prefer minimal, targeted changes. Do not perform unrelated refactoring, optimizations, or full-project audits.
5. Do not use parallel agents unless necessary and approved by the project owner.
6. If unexpected issues require substantial additional work outside the agreed scope, report them and request approval.
7. Stop after completing the agreed task. Do not start the next task or development stage without approval.

## Architecture and implementation

8. Keep the architecture simple and avoid unnecessary dependencies.
9. Prioritize energy efficiency, reliability, and preserving normal macOS behavior.
10. Discuss changes to agreed requirements or architecture with the project owner before implementing them.
11. Prefer Apple system frameworks, existing system tools, and Swift Package Manager. Obtain approval before installing additional global tools, Homebrew packages, or third-party dependencies.

## Testing and verification

12. Perform verification proportional to the scope and risk of the changes.
13. Prefer targeted tests for affected functionality. Run the full test suite when required by significant changes, regression risk, or release preparation.
14. Avoid redundant tests, repeated successful checks, and unnecessary rebuilds.
15. Do not repeat previous experiments unless new evidence or implementation changes justify them.
16. Report verification results and any remaining limitations. Never claim that untested functionality has been verified.

## Documentation and Git

17. Update `PROGRESS.md` concisely after meaningful, completed, and verified development tasks.
18. Record only significant technical or architectural decisions in `DECISIONS.md`.
19. Avoid unrelated documentation updates.
20. Commit and push only with the project owner's explicit permission.

## Communication

21. Keep explanations, plans, progress updates, and final reports concise and actionable.
22. Communicate with the project owner in Russian.