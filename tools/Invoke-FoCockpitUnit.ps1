param([Parameter(Mandatory)][string]$SourcePath)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$PSNativeCommandUseErrorActionPreference = $false
if (-not $IsLinux) { throw 'Cockpit deterministic suites require Linux.' }

$image = 'node@sha256:e5a8dee7bc1e6a215d224a7ef8206f7e77271bc3cabd5febf2beafac0674f174'
& docker pull --platform linux/amd64 $image *> $null
if ($LASTEXITCODE -ne 0) { throw 'Cockpit runner image unavailable.' }

$work = [IO.Directory]::CreateTempSubdirectory('fo-cockpit-ci-').FullName
try {
    $stage = Join-Path $work 'source'
    $archive = Join-Path $work 'source.tar'
    $null = [IO.Directory]::CreateDirectory($stage)
    & chmod 755 $stage *> $null
    if ($LASTEXITCODE -ne 0) { throw 'Cockpit source staging failed.' }
    & git -C $SourcePath archive "--output=$archive" HEAD *> $null
    if ($LASTEXITCODE -ne 0) { throw 'Cockpit source staging failed.' }
    & tar -xf $archive -C $stage *> $null
    if ($LASTEXITCODE -ne 0) { throw 'Cockpit source staging failed.' }

    $dockerArgs = @(
        'run', '--rm', '--pull=never', '--platform=linux/amd64', '--network=none', '--read-only',
        '--user=1000:1000', '--cap-drop=ALL', '--security-opt=no-new-privileges',
        '--log-driver=none', '--pids-limit=128', '--memory=1g',
        '--tmpfs', '/tmp:rw,noexec,nosuid,nodev,size=128m,mode=1777',
        '--mount', "type=bind,src=$stage,dst=/source,readonly", '--workdir', '/source',
        '--entrypoint', 'node', $image, '--test', 'candidate.test.mjs', 'tests/dom-parity.test.mjs',
        'deploy/publish.test.mjs', 'collector/lib/dashboard.test.ts', 'collector/refresh.test.ts'
    )
    & docker @dockerArgs *> $null
    if ($LASTEXITCODE -ne 0) { throw 'Cockpit deterministic suites failed. Private stdout/stderr is not published.' }
    Write-Host 'Cockpit deterministic suites passed.'
} finally {
    [IO.Directory]::Delete($work, $true)
}
