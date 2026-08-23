# SIGAA Agent Skill

A portable [Agent Skills](https://agentskills.io) package for read-only access
to SIGAA (Sistema Integrado de Gestão de Atividades Acadêmicas) portals. It uses
standard `SKILL.md`, `scripts/`, and `references/` conventions and does not
depend on a specific model or agent framework.

## Capabilities

- Authenticate through CAS SSO or the institution's direct SIGAA login
- Read student status, current classes, enrollment requests, grades, history,
  and schedules
- Read professor classes, student lists, pending attendance views, and schedules
- Handle multiple Brazilian institutional deployments and username conventions
- Keep credentials out of command arguments and protect temporary cookies

The bundled commands are read-only. They do not submit grades, attendance, or
enrollment changes.

## Requirements

- Bash
- `curl`
- Python 3
- An authorized SIGAA account
- Network access to the institution's SIGAA and authentication services

## Installation

Install the complete repository as one directory named `sigaa-skill`.

For Claude Code:

```bash
git clone https://github.com/olegantonov/sigaa-skill.git \
  ~/.claude/skills/sigaa-skill
```

For Codex:

```bash
git clone https://github.com/olegantonov/sigaa-skill.git \
  ~/.codex/skills/sigaa-skill
```

For another Agent Skills-compatible client, copy or clone the repository into
that client's skills directory. An agent without automatic discovery can read
`SKILL.md` and run the scripts when it has filesystem, shell, and network access.

## Configuration

```bash
export SIGAA_URL='https://sigaa.example.edu.br'
export SIGAA_USER='institution_login'
export SIGAA_PASSWORD='account_password'
```

Use environment variables or a secure runtime secret store. Do not pass the
password as a positional argument or commit it to a file.

## One-off usage

The operation scripts log in automatically and delete their temporary session
cookie when they finish:

```bash
bash scripts/sigaa_student.sh status
bash scripts/sigaa_student.sh enrollment-result
bash scripts/sigaa_student.sh grades
bash scripts/sigaa_professor.sh classes
bash scripts/sigaa_professor.sh students 123456
```

## Reuse one session

```bash
source scripts/sigaa_login.sh
bash scripts/sigaa_student.sh status
bash scripts/sigaa_student.sh grades
sigaa_logout
```

The login script clears `SIGAA_PASSWORD` after authentication. It deliberately
does not overwrite the caller's shell options or existing EXIT trap.

## Project structure

```text
sigaa-skill/
├── SKILL.md
├── README.md
├── LICENSE
├── scripts/
│   ├── sigaa_login.sh
│   ├── sigaa_student.sh
│   └── sigaa_professor.sh
├── references/
    ├── institutions.md
    ├── student-guide.md
    └── professor-guide.md
└── tests/
    ├── bin/curl
    └── test_session.sh
```

## Documentation

- [Skill instructions](SKILL.md)
- [Institution and login reference](references/institutions.md)
- [Student portal guide](references/student-guide.md)
- [Professor portal guide](references/professor-guide.md)
- [Agent Skills specification](https://agentskills.io/specification)

## License

MIT License. See [LICENSE](LICENSE).

Created by **Daniel Marques** ([@olegantonov](https://github.com/olegantonov)).
