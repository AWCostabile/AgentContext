# Registries broken on purpose

Each file has the one defect its name says, led by the check id it fires (C15 to C17,
`blueprint/common/HYGIENE.md`). They are the one place here where a registry is written as text:
everywhere else the command `ac³ registry` writes it, and the command refuses to write these.
`tests/check.sh` proves that each fires its own id and no other. Never repair one.
