# Repository guidelines

- Use English for repository work, including issues, commits, PRs, and documentation.
- Before implementing a feature, find or open a GitHub issue. Reference its number in commits and the PR. The user assigns milestones.
- Keep `README.md` brief. Put details in `docs/` and link to the source of frequently changing information instead of duplicating it.
- For a separate GitHub Actions build test, push a dedicated test branch and manually run the workflow on that branch.
- Submit changes via a PR to `main`. Leave merging to the user.

## Commit format

```text
<description>

<optional details>

Co-authored-by: Agent Name <agent-email>
Requested-model: <model name>
```

Both trailers are required. Use the contributing agent’s own name and email.
Use the model name provided by the user or available in the session. If unknown, ask the user before committing. Verify both trailers before pushing.
