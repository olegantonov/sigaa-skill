# SIGAA Agent Skill

**Resumo em português.** Skill para agentes de código compatíveis com `SKILL.md`
(como Claude Code e Codex) que deixa estudantes e professores de instituições com
SIGAA consultarem notas, turmas, histórico e horários pelo agente, sem navegar
pelos menus do portal.

- **Só leitura.** Os scripts não lançam notas, frequência nem pedidos de matrícula.
- **Suas credenciais, na sua máquina.** Você usa a sua própria conta. Os scripts
  leem login e senha das variáveis de ambiente `SIGAA_URL`, `SIGAA_USER` e
  `SIGAA_PASSWORD` no computador onde o agente roda e enviam esses dados apenas
  ao formulário de login da sua instituição. Você não passa a senha como
  argumento, e os scripts não a gravam em disco. O `curl` recebe a senha pela
  entrada padrão, e não pela linha de comando, por isso ela não aparece na
  lista de processos (`ps`). O cookie da sessão fica num arquivo temporário com
  permissão 600 e é apagado no fim.
- **Projeto independente.** Não é ferramenta oficial do SIGAA e não tem vínculo
  com a UFRN, que desenvolve o sistema, nem com as instituições que o usam. Os
  scripts leem as mesmas páginas que você abre no navegador.
- **Estado atual.** Versão 2.0.0. Os testes automáticos simulam o login com um
  `curl` falso e não acessam nenhum SIGAA real. Cada instituição pode ter um HTML
  diferente, então alguma consulta pode exigir ajuste.

O restante deste documento está em inglês.

![How sigaa-skill works: you ask the agent, the skill runs a script, the script reads SIGAA pages and returns text](docs/how-it-works.svg)

## What it is

sigaa-skill is a skill for coding agents that read `SKILL.md` files in the
[Agent Skills](https://agentskills.io) format. It gives the agent three shell
scripts that log in to SIGAA (Sistema Integrado de Gestão de Atividades
Acadêmicas) with your own account and read pages from the student or professor
portal. SIGAA has no uniform public API, so the scripts fetch the same JSF pages
you see in a browser and turn them into text.

It is for students and professors at Brazilian institutions that run SIGAA and
want to ask an agent for grades, classes, schedules or class lists.

## What the skill can do

All operations read data. None of them submits a form that changes your
academic record.

| Script | Command | What it returns | SIGAA page or menu action |
|---|---|---|---|
| `sigaa_student.sh` | `status` | Enrollment status and program info | `/sigaa/portais/discente/discente.jsf` |
| | `enrollments` | Current semester classes | `/sigaa/portais/discente/discente.jsf` |
| | `enrollment-result` | Enrollment request status (SUBMETIDA, DEFERIDA, NEGADA) | `matriculaGraduacao.verComprovanteSolicitacoes` |
| | `grades` | Grades report | `relatorioNotasAluno.gerarRelatorio` |
| | `history` | Academic history | `portalDiscente.historicoComDadosAdicionais` |
| | `schedule` | Class schedule | `/sigaa/portais/discente/turmas.jsf` |
| `sigaa_professor.sh` | `classes` | Current classes | `/sigaa/verPortalDocente.do` |
| | `students <class_id>` | Students in one class | `/sigaa/graduacao/turma/discente/lista.jsf?id=<class_id>` |
| | `attendance` | Classes with pending attendance | `frequenciaAluno.listarTurmasComFrequenciaPendente` |
| | `schedule` | Teaching schedule | `horarioDocente.visualizarHorario` |

Menu actions are POST requests to the portal page with a fresh
`javax.faces.ViewState`, your numeric user ID and a `jscook_action` value. The
scripts print plain text or tab-separated table rows, and the agent summarizes
the fields you asked for.

`sigaa_login.sh` opens `/sigaa/verTelaLogin.do`. If SIGAA redirects to a CAS SSO
server, the script fills the CAS form (`lt`, `execution`). Otherwise it posts to
`/sigaa/logar.do`.

## Your credentials

- You log in with your own SIGAA account. Use only an account and institution
  you are allowed to use.
- The scripts read `SIGAA_URL`, `SIGAA_USER` and `SIGAA_PASSWORD` from
  environment variables on the machine where the agent runs.
- They send the login and password only to the login form that `SIGAA_URL`
  leads to: the SIGAA page itself or the CAS SSO page it redirects to. The
  scripts contact no other server.
- You don't pass the password as an argument to the scripts, and they don't
  write it to disk. `curl` reads the password from standard input, not from
  its command line, so it does not show up in the process list (`ps`). After a successful login, `sigaa_login.sh` unsets `SIGAA_PASSWORD` in the
  shell that sourced it.
- The session cookie lives in a temporary file created with mode 600. One-off
  commands delete it on exit. For a reused session, `sigaa_logout` deletes it.

This is an independent project. It is not an official SIGAA tool and has no
affiliation with UFRN, which develops SIGAA, or with any institution that runs
it.

## Requirements

- Bash
- `curl`
- Python 3 (standard library only)
- GNU `grep`: `enrollments` and `enrollment-result` call `grep -P`
- A SIGAA account you are authorized to use
- Network access to your institution's SIGAA and its login service

## Installation

Install the complete repository as one directory named `sigaa-skill`.

Claude Code:

```bash
git clone https://github.com/olegantonov/sigaa-skill.git \
  ~/.claude/skills/sigaa-skill
```

Codex:

```bash
git clone https://github.com/olegantonov/sigaa-skill.git \
  ~/.codex/skills/sigaa-skill
```

For another Agent Skills client, clone the repository into that client's skills
directory. An agent without automatic discovery can read `SKILL.md` and run the
scripts if it has filesystem, shell and network access.

## Configuration

Set these variables in the environment where the agent runs. Keep them out of
prompts, command arguments and version control.

| Variable | Content |
|---|---|
| `SIGAA_URL` | Base URL of your institution's SIGAA, starting with `https://` and without the `/sigaa/...` path |
| `SIGAA_USER` | Your SIGAA login, in the format your institution uses |
| `SIGAA_PASSWORD` | Your SIGAA password |

[references/institutions.md](references/institutions.md) lists base URLs, login
types and username formats for several institutions.

## Usage

Ask the agent in plain language, for example "what are my grades this
semester?". The agent reads `SKILL.md`, runs the matching script and summarizes
the output.

You can also run the scripts yourself. Each command logs in, runs and deletes its
temporary cookie:

```bash
bash scripts/sigaa_student.sh status
bash scripts/sigaa_student.sh enrollment-result
bash scripts/sigaa_student.sh grades
bash scripts/sigaa_professor.sh classes
bash scripts/sigaa_professor.sh students <class_id>
```

To run several commands with one session:

```bash
source scripts/sigaa_login.sh
bash scripts/sigaa_student.sh status
bash scripts/sigaa_student.sh grades
sigaa_logout
```

Sourcing the login script exports `SIGAA_COOKIE_FILE`, `SIGAA_USER_ID` and
`SIGAA_BASE_URL` and defines `sigaa_logout`. It leaves your shell options and
existing EXIT trap untouched.

## Current status

- Version 2.0.0, from the `SKILL.md` metadata.
- `tests/test_session.sh` runs direct and CAS login against a fake `curl`
  (`tests/bin/curl`). It checks the user ID, the cookie mode, the cleared
  password and the deleted cookie. No test contacts a real SIGAA.
- GitHub Actions validates the skill with `skills-ref` and runs the tests on each
  push.
- SIGAA markup differs between institutions and versions. If a menu action differs
  in your deployment, SIGAA may return the portal page instead of the report.
  The guides in `references/` describe how to adapt.

## Project structure

```text
sigaa-skill/
├── SKILL.md
├── README.md
├── LICENSE
├── docs/
│   └── how-it-works.svg
├── scripts/
│   ├── sigaa_login.sh
│   ├── sigaa_student.sh
│   └── sigaa_professor.sh
├── references/
│   ├── institutions.md
│   ├── student-guide.md
│   └── professor-guide.md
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
