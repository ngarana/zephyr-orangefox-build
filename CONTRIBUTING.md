# Contributing to OrangeFox for Redmi Note 17 (zephyr)

Thank you for your interest in contributing! This document outlines the process for submitting changes, reporting issues, and the development workflow.

## Code of Conduct

By participating in this project, you agree to abide by our [Code of Conduct](CODE_OF_CONDUCT.md). Please be respectful and constructive in all interactions.

## How to Contribute

### Reporting Issues

Before opening an issue, please:
1. Search existing issues to avoid duplicates
2. Provide clear reproduction steps
3. Include relevant logs (`adb logcat`, `dmesg`, build logs)
4. Specify your device variant, HyperOS version, and OrangeFox version

### Submitting Patches

1. **Fork** the repository and create a feature branch
2. **Make your changes** following the coding standards below
3. **Test thoroughly** - build and flash on a real device if possible
4. **Submit a Pull Request** with a clear description of:
   - What the change does
   - Why it's needed
   - How it was tested
   - Any known limitations

### Development Workflow

#### Prerequisites
- Docker (for reproducible builds)
- `repo` tool, `adb`, `fastboot`
- Python 3.8+
- ~200 GB disk space

#### Building
```bash
# Build Docker image
docker build -t fox-builder:22.04 docker/

# Sync sources (first time)
bash -c "$(curl -fsSL https://gitlab.com/OrangeFox/sync/-/raw/03434a8/sync.sh)" 14.1

# Build recovery
scripts/run-build.sh

# Build kernel with SUSFS (requires stock boot/modules)
scripts/run-kernel-susfs.sh
```

#### Testing
- Test on actual Redmi Note 17 (zephyr) hardware
- Verify: decryption, touch, haptics, clock, ADB, MTP, backup/restore
- Check kernel logs for regressions
- Run module CRC verification: `python3 tools/check-modversions.py ...`

### Coding Standards

#### Shell Scripts
- Use `#!/usr/bin/env bash` with `set -euo pipefail`
- Follow Google Shell Style Guide
- Use `shellcheck` for linting
- Keep functions small and focused

#### Python Scripts
- Type hints required (`mypy` compatible)
- Follow PEP 8 (use `ruff` or `black`)
- Document public functions with docstrings

#### Kernel Patches
- Submit as separate commits with clear subjects
- Include `Signed-off-by` trailer
- Reference upstream commits/tags when applicable
- Test on target kernel version before submitting

#### Device Tree (device_xiaomi_zephyr/)
- This is a submodule: [ngarana/device_xiaomi_zephyr](https://github.com/ngarana/device_xiaomi_zephyr)
- Submit device tree changes upstream to that repository
- Keep `fox-14.1` branch rebased on OrangeFox upstream

### Commit Message Format

```
<type>(<scope>): <short summary>

<longer description if needed>

<footer>
```

Types: `build`, `kernel`, `recovery`, `scripts`, `docs`, `ci`, `chore`

Example:
```
kernel(susfs): fix ksu_su_compat_enabled size mismatch

Change ksu_su_compat_enabled from 1-byte bool to DEFINE_STATIC_KEY_TRUE
to match susfs4ksu's common/fs/{exec,open,stat}.c expectations.

Fixes: #123
Signed-off-by: Name <email@example.com>
```

### Pull Request Checklist

- [ ] Code builds without errors
- [ ] Tested on device (or CI passes)
- [ ] No sensitive data in changes (keys, IMEI, personal paths)
- [ ] Commit messages follow format
- [ ] Documentation updated if needed
- [ ] Changelog entry added (if applicable)

### License

By contributing, you agree that your contributions will be licensed under the [GPL-3.0](LICENSE) (same as the project).

### Questions?

Open a GitHub Discussion or issue for questions about the contribution process.