# Disenqueue Scripts

This folder contains the PowerShell scripts used to build and link the addon during development.

## Scripts

- `build.ps1` builds `dist/Disenqueue-<version>.zip`, one package for Retail, PTR, and Classic MoP.
- `validate.ps1` builds that package and checks the source TOC, interface versions, and package contents.
- `test.ps1` runs the test suite, and luacheck when it is installed.
- `check-api.lua` checks that the game functions in `tests/wow_api.lua` still exist. CI runs it.
- `link-addon.ps1` creates a junction from the game AddOns folder to this repository.
- `unlink-addon.ps1` removes the junction created by `link-addon.ps1`.
- `retail/`, `retail-ptr/`, and `classic/mop/` contain variant-specific link scripts.

## Build

Run the build from this directory:

```powershell
cd d:\Repos\Disenqueue\scripts
./build.ps1
```

Run the release validation check:

```powershell
./validate.ps1
```

To validate existing archives without rebuilding:

```powershell
./validate.ps1 -SkipBuild
```

To bump the addon version before building:

```powershell
./build.ps1 -Bump patch
```

Run the tests, or only those whose name contains some text:

```powershell
./test.ps1
./test.ps1 combat
```

## Notes

- Code files come from the TOC, so a new Lua file must be listed there. `validate.ps1` reports any that are not.
- `build.ps1` and `.pkgmeta` must package the same files. CI runs `validate.ps1` on the package that `.pkgmeta` produces.
- Version bumps update both `Disenqueue.toc` and `core/Core.lua`.
- To support a new interface version, update `Disenqueue.toc`, `$expectedInterfaces` in `validate.ps1`, and `BUILDS` in `tests/wow.lua`.
