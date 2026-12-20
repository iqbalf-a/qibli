# Qibli

## Commit messages

Before each commit, review the staged diff and check the proposed subject
against these rules. Use [Conventional Commits](https://www.conventionalcommits.org/en/v1.0.0/)
for every new commit, including merge and squash commits.

- Use `type(scope): description` or `type: description`. Include one space
  after the colon. Use a short, lowercase scope when it clarifies the change.
- Choose a lowercase type from `feat`, `fix`, `refactor`, `perf`, `docs`,
  `test`, `style`, `build`, `ci`, `chore`, or `revert`.
- Write a concise English description starting with an imperative verb
  in lowercase. Omit the final period.
- For a breaking change, add `!` before the colon and explain the migration
  in the body. Separate any body or footers from the subject with a blank line.
- Apply these rules to new commits. Leave published history intact.

### Examples

```text
feat(widget): add a home screen prayer widget
fix(adhan): keep playback going when the notification shade opens
refactor(audio): reuse adhan recordings for previews
ci: verify both APKs before publishing
docs: explain how to update Qibli
chore: merge prayer widget changes into master
```
