<#
    deploy.ps1 - Deploy 123 (and optionally the dev probe) into
    the WoW: Forever AddOns folder.

    The addon's files are the git-tracked files outside the dev-only folders
    (tests, Tools, docs, .github, ...), copied with their folder structure,
    so untracked scratch folders never reach the client. The repo keeps
    `## Version: @project-version@` for the packager; the deployed TOC gets
    `## Version: dev`. A file the previous deploy wrote that is no longer
    tracked is removed.

    The embedded libraries, LibGlass-1.0 and LibShowcase-1.0, each deploy
    through their own checkout's Tools\deploy.ps1. Which checkouts (#71): each
    library at its .pkgmeta pin, what the release ships. The shared
    Use-LibAt.ps1 -Pin -KeepSet makes clean cached copies at the pins and prints
    each one's commit; with -PassThru it sets nothing in the session. If a pin
    can't be resolved, nothing is deployed. What wins over the pin:
      - -LibGlass / -LibShowcase <path>;
      - then $env:LIBGLASS / $env:LIBSHOWCASE, so Use-LibAt.ps1 -Lib LibGlass
        -PR <n> -Deploy deploys that pull request.
    -SiblingLibs skips the pins, to try local library work: a library with
    neither is then the sibling checkout, on whatever branch it is.

    The probe is a ForeverProbe module: -Probe and -ProbeOnly hand it to the
    ForeverProbe checkout's own Tools\deploy.ps1 -Module ($env:FOREVERPROBE,
    else ..\ForeverProbe; #70). It checks the module (its TOC's files, luac -p),
    deploys the host, copies only what the TOC lists, stamps the copied TOC with
    ## X-FP-Commit, lints the globals and removes files the TOC no longer lists.
    A refusal copies nothing.

    Usage:
        pwsh Tools/deploy.ps1                 # addon only
        pwsh Tools/deploy.ps1 -Probe          # addon + OneTwoThreeProbe
        pwsh Tools/deploy.ps1 -ProbeOnly      # just OneTwoThreeProbe
        pwsh Tools/deploy.ps1 -SiblingLibs    # with ..\LibGlass and ..\LibShowcase as they are
        pwsh Tools/deploy.ps1 -AddOnsPath "D:\...\_forever_\Interface\AddOns"
#>

param(
    [string]$AddOnsPath = "C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns",
    [switch]$Probe,
    [switch]$ProbeOnly,
    [switch]$SiblingLibs,
    [string]$LibGlass = "",
    [string]$LibShowcase = "",
    [string]$Lua = "C:\Program Files (x86)\Lua\5.1\lua.exe"
)

$ErrorActionPreference = "Stop"
$RepoRoot = Split-Path -Parent $PSScriptRoot
$AddonName = "123"
$DevOnly = @("tests/", "Tools/", "docs/", ".github/", ".claude/")
$DevFiles = @(".gitignore", ".gitattributes", ".pkgmeta", "AGENTS.md", "CLAUDE.md", "README.md", "CHANGELOG.md")

if (-not (Test-Path $AddOnsPath)) {
    Write-Error "AddOns path not found: $AddOnsPath"
    exit 1
}
$AddOnsPath = (Resolve-Path -LiteralPath $AddOnsPath).Path
# Absolute too: ForeverProbe's deploy looks for luac beside it after changing
# folder.
if (Test-Path -LiteralPath $Lua) { $Lua = (Resolve-Path -LiteralPath $Lua).ProviderPath }

function Get-ShippedFiles {
    Push-Location $RepoRoot
    try {
        $files = @(git ls-files)
        if ($LASTEXITCODE -ne 0) { throw "git ls-files failed" }
    } finally { Pop-Location }
    return @($files | Where-Object {
        $f = $_
        -not ($DevFiles -contains $f) -and -not ($DevOnly | Where-Object { $f.StartsWith($_) })
    })
}

# The libraries: the path passed as a parameter, the variable Use-LibAt.ps1
# sets, and the sibling checkout's folder.
$Libraries = @(
    @{ Name = "LibGlass-1.0"; Param = $LibGlass; Var = "LIBGLASS"; Folder = "LibGlass" },
    @{ Name = "LibShowcase-1.0"; Param = $LibShowcase; Var = "LIBSHOWCASE"; Folder = "LibShowcase" }
)

# Each library's checkout, all found before anything is copied. Without
# -SiblingLibs, one that isn't passed must come back from Use-LibAt.ps1, or the
# deploy stops here: never a silent sibling.
function Resolve-Libraries {
    $pins = $null
    if ($SiblingLibs) {
        Write-Host "-SiblingLibs: not at the .pkgmeta pins" -ForegroundColor Yellow
    } elseif ($Libraries | Where-Object { -not $_.Param }) {
        $useLibAt = "C:\Projects\WoW\References\Tools\Use-LibAt.ps1"
        Write-Host "Libraries at their .pkgmeta pins (-SiblingLibs for the sibling checkouts):" -ForegroundColor Cyan
        # A library passed as a parameter needs no pin: its variable holds the
        # path during the call, so -KeepSet skips it, then goes back.
        $before = @{}
        foreach ($lib in $Libraries | Where-Object { $_.Param }) {
            $before[$lib.Var] = [Environment]::GetEnvironmentVariable($lib.Var)
            [Environment]::SetEnvironmentVariable($lib.Var, $lib.Param)
        }
        try {
            $global:LASTEXITCODE = 0
            $pins = & $useLibAt -Repo $RepoRoot -Pin -KeepSet -PassThru |
                Where-Object { $_ -is [Collections.IDictionary] } | Select-Object -Last 1
            if ($LASTEXITCODE -ne 0) { $pins = $null }
        } catch {
            Write-Host $_.Exception.Message -ForegroundColor Red
        } finally {
            # A $null passed to SetEnvironmentVariable arrives as "", which
            # leaves the variable set and empty in the caller's session.
            foreach ($var in $before.Keys) {
                if ($null -eq $before[$var]) { Remove-Item "Env:$var" -ErrorAction SilentlyContinue }
                else { [Environment]::SetEnvironmentVariable($var, $before[$var]) }
            }
        }
        $missing = @($Libraries | Where-Object { -not $_.Param -and -not ($pins -and $pins[$_.Var]) } | ForEach-Object { $_.Name })
        if ($missing) {
            throw "the libraries' pins could not be resolved by $useLibAt (no $($missing -join ', ')); nothing was deployed (-SiblingLibs deploys the sibling checkouts)"
        }
    }
    foreach ($lib in $Libraries) {
        $envValue = [Environment]::GetEnvironmentVariable($lib.Var)
        $lib.Root, $from = if ($lib.Param) { $lib.Param, "passed as a parameter" }
            elseif ($pins) { $pins[$lib.Var], $null }   # Use-LibAt.ps1 printed it
            elseif ($envValue) { $envValue, "`$env:$($lib.Var) is set" }
            else { (Join-Path (Split-Path -Parent $RepoRoot) $lib.Folder), "the sibling checkout" }
        if ($from) { Write-Host "  $($lib.Name): $($lib.Root) ($from)" -ForegroundColor Cyan }
        if (-not (Test-Path -LiteralPath (Join-Path $lib.Root "Tools\deploy.ps1"))) {
            throw "$($lib.Name) checkout not found at $($lib.Root); nothing was deployed"
        }
    }
}

# What the packager ships is the .pkgmeta tag. Another checkout is legitimate
# (trying a library change), but the in-game check then isn't of the release:
# say so.
function Write-PinStatus($Lib) {
    $pkg = Get-Content -LiteralPath (Join-Path $RepoRoot ".pkgmeta") -Raw
    $m = [regex]::Match($pkg, "Libs/" + [regex]::Escape($Lib.Name) + ":\s*\r?\n\s*url: [^\r\n]+\r?\n\s*(?:tag|commit): (\S+)")
    if (-not $m.Success) { Write-Host "  WARNING: no pin for $($Lib.Name) in .pkgmeta" -ForegroundColor Yellow; return }
    $pin = $m.Groups[1].Value
    $want = git -C $Lib.Root rev-parse --verify --quiet "$pin^{commit}" 2>$null
    $head = git -C $Lib.Root rev-parse HEAD 2>$null
    $dirty = git -C $Lib.Root status --porcelain 2>$null
    if (-not $want -or $want -ne $head -or $dirty) {
        Write-Host "  WARNING: $($Lib.Name) at $($Lib.Root) is not at the .pkgmeta pin ($pin)$(if ($dirty) { ', or has uncommitted changes' }): this deploy tests a library the release won't ship" -ForegroundColor Yellow
    }
}

function Deploy-Library($Lib) {
    Write-PinStatus $Lib
    & pwsh -NoProfile -File (Join-Path $Lib.Root "Tools\deploy.ps1") -Addon $AddonName -AddOnsPath $AddOnsPath -Lua $Lua
    if ($LASTEXITCODE -ne 0) { throw "$($Lib.Name) deploy refused; $AddonName's own files were not touched" }
}

function Deploy-Addon {
    $dest = Join-Path $AddOnsPath $AddonName
    $files = Get-ShippedFiles
    foreach ($f in $files) {
        if (-not (Test-Path -LiteralPath (Join-Path $RepoRoot $f))) { throw "tracked file missing on disk: $f" }
    }

    # Libraries first: a refusal there leaves the addon's own files untouched.
    Resolve-Libraries
    foreach ($lib in $Libraries) { Deploy-Library $lib }

    Write-Host "Deploying $AddonName -> $dest" -ForegroundColor Cyan
    New-Item -ItemType Directory -Force $dest | Out-Null
    foreach ($f in $files) {
        $src = Join-Path $RepoRoot $f
        $target = Join-Path $dest $f
        $dir = Split-Path -Parent $target
        if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force $dir | Out-Null }
        if ($f -like "*.toc") {
            (Get-Content -LiteralPath $src -Raw) -replace '## Version: @project-version@', '## Version: dev' |
                Set-Content -LiteralPath $target -NoNewline
        } else {
            Copy-Item -LiteralPath $src -Destination $target -Force
        }
    }
    Write-Host "  $($files.Count) files"

    # Remove what an earlier deploy wrote and git no longer tracks. Libs\ is
    # owned by the library deploys.
    $manifest = Join-Path $dest ".onetwothree-deploy.txt"
    if (Test-Path $manifest) {
        foreach ($old in Get-Content $manifest) {
            if ($old -and -not ($files -contains $old)) {
                $p = Join-Path $dest $old
                if (Test-Path -LiteralPath $p) {
                    Write-Host "  removing stale $old" -ForegroundColor DarkYellow
                    Remove-Item -LiteralPath $p -Force
                }
            }
        }
    }
    $files | Set-Content $manifest
}

# The probe is a ForeverProbe module (#35), deployed by the ForeverProbe checkout.
$ForeverProbe = if ($env:FOREVERPROBE) { $env:FOREVERPROBE } else { Join-Path (Split-Path -Parent $RepoRoot) "ForeverProbe" }

function Deploy-Probe {
    $hostDeploy = Join-Path $ForeverProbe "Tools\deploy.ps1"
    if (-not (Test-Path -LiteralPath $hostDeploy)) {
        Write-Error "ForeverProbe checkout not found at $ForeverProbe (or set `$env:FOREVERPROBE)"; exit 1
    }
    # A checkout from before ForeverProbe#47 has no -Module: it would deploy
    # only the host and exit 0.
    if (-not (Get-Command -Name $hostDeploy).Parameters.ContainsKey("Module")) {
        Write-Error "ForeverProbe at $ForeverProbe has no deploy.ps1 -Module (ForeverProbe#47): update that checkout"; exit 1
    }
    & pwsh -NoProfile -File $hostDeploy -AddOnsPath $AddOnsPath -Module (Join-Path $RepoRoot "Tools\OneTwoThreeProbe") -Lua $Lua
    if ($LASTEXITCODE -ne 0) { Write-Error "probe deploy refused (OneTwoThreeProbe)"; exit 1 }
}

if (-not $ProbeOnly) { Deploy-Addon }
if ($Probe -or $ProbeOnly) { Deploy-Probe }

Write-Host ""
Write-Host "Done. In game:  /console scriptErrors 1  then  /reload" -ForegroundColor Green
Write-Host "Check the AddOn list: enabled AND not flagged out of date." -ForegroundColor Green
