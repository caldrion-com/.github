# Caldrion — organization profile and GitHub defaults

Organization profile for Caldrion, with default issue templates and pull request template for every [caldrion-com](https://github.com/caldrion-com) repository without its own.

## Overview

The special `.github` repository of the [caldrion-com](https://github.com/caldrion-com) organization. GitHub reads it in two ways:

- `profile/README.md` is shown on the organization's page at https://github.com/caldrion-com. Edit it to change that page.
- Files under `.github/` and `SECURITY.md` are the **defaults** for every repository in the organization that has no files of its own: issue templates, the pull request template and the security policy.

## Features

- Organization profile (`profile/README.md`), with the organization's mark.
- Default issue templates, each setting an organization issue type (Initiative > Epic > Feature / Task / Bug):
  - **Bug** (type Bug), **Work item** and **Decision needed** (type Task): Markdown templates.
  - **Feature request** (type Feature), **Epic** and **Initiative**: issue forms (YAML).
- Issue chooser links (`config.yml`): Caldrion website (https://www.caldrion.com); Contact Caldrion (https://www.caldrion.com/contact). Blank issues are allowed.
- Default pull request template (`.github/pull_request_template.md`).
- Organization security policy (`SECURITY.md`), the default for every repository without its own.
- Offline pull request checks (`.ci-local`, `scripts/check-repo.rb`): YAML parses, issue forms and their config have the shape GitHub needs, no issue-form option names a quarter ("Qn YYYY") that has already ended (UTC), the Markdown templates' front matter is complete, the profile exists, and every local file a Markdown file links to is there. A self-test (`scripts/check-repo-test.rb`), which `.ci-local` runs second, checks that each rule still fires on a fixture that breaks it.

## Tech stack

Markdown, Markdown issue templates and GitHub issue-form YAML, plus a Ruby check script (standard library only). No build or runtime.

## Repository structure

```
profile/README.md                           the organization profile shown on github.com/caldrion-com
profile/caldrion-mark.png                   the organization's mark, used by the profile
.github/ISSUE_TEMPLATE/bug.md               Bug template (type Bug)
.github/ISSUE_TEMPLATE/config.yml           issue chooser: blank issues allowed; contact links
.github/ISSUE_TEMPLATE/decision-needed.md   Decision needed template (type Task)
.github/ISSUE_TEMPLATE/epic.yml             Epic form (type Epic)
.github/ISSUE_TEMPLATE/feature.yml          Feature request form (type Feature)
.github/ISSUE_TEMPLATE/initiative.yml       Initiative form (type Initiative)
.github/ISSUE_TEMPLATE/work-item.md         Work item template (type Task)
.github/pull_request_template.md            default pull request template
.ci-local                                   pull request checks Factory runs on a Mac
README.md                                   this file
SECURITY.md                                 organization security policy (the default for every repository)
scripts/check-repo.rb                       the offline repository check
scripts/check-repo-test.rb                  self-test: each check rule fires on a fixture that breaks it
```

## Getting started

Prerequisites: write access to `caldrion-com/.github` and the GitHub CLI (`gh`) or a browser, and Ruby for the check.

```sh
gh repo clone caldrion-com/.github
cd .github
ruby scripts/check-repo.rb        # the same check pull requests run
ruby scripts/check-repo-test.rb   # its self-test, which pull requests run second
# edit profile/README.md or a file under .github/, then open a pull request
```

There is nothing to install or build. No environment variables or secrets.

## Deployment

Changes take effect as soon as they reach `main`: the profile on https://github.com/caldrion-com updates at once, and the default templates apply to every repository without its own. This repository must stay **public** for GitHub to use it and show the profile. A repository with its own `.github/ISSUE_TEMPLATE/` folder or pull request template uses those instead.

Issues are turned off on this repository itself (decided 28 Dec 2026). It is the organization's only public repository, so an issue here would be public to anyone, and a security report or personal details could end up posted in the open. Work on this repository is tracked in pull requests and the internal backlog; questions and private reports go to the [contact form](https://www.caldrion.com/contact). The default issue templates still apply to the other repositories.

## Related repositories

- [All caldrion-com repositories](https://github.com/orgs/caldrion-com/repositories) (the profile describes them).
- `caldrion-com/.github-private` (private): the members-only organization profile.

## Security

Please do not report a vulnerability in a public issue. Report it privately:

- Send a message through the contact form at [www.caldrion.com/contact](https://www.caldrion.com/contact), the contact published in [www.caldrion.com/.well-known/security.txt](https://www.caldrion.com/.well-known/security.txt). Start the message with "Security".

The full policy is [SECURITY.md](SECURITY.md).

## License / ownership

Proprietary — © Caldrion LLC. All rights reserved.
