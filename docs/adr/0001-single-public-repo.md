# Single public repository in the private working tree

Keep the public repository in the existing private working tree and expose only an explicit allowlist through `.gitignore`. This favors one fact and one owner, avoiding documentation drift; a privacy pre-commit hook guards publication. Activate it with `git config core.hooksPath .githooks`; retain the manual staged check. Considered alternatives: a separate export copy, or moving private directories out of the working tree.
