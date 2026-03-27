# claude-upgrade

One-command fix kit for the 10 most common Claude Code breakpoints.

## Install

```bash
git clone https://github.com/<your-org>/claude-upgrade
cd claude-upgrade
./install.sh
```

## Per-project setup (optional)

```bash
cd your-project
/path/to/claude-upgrade/project-init.sh
```

Then fill in the generated `CLAUDE.md` sections.

## What it fixes

See [docs/what-this-fixes.md](docs/what-this-fixes.md).

## Update

```bash
git pull && ./install.sh --update
```

## Uninstall

```bash
./uninstall.sh
```

## Contributing

See [docs/contributing.md](docs/contributing.md).
