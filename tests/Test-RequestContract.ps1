$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$root = Split-Path -Parent $PSScriptRoot
$resolver = Join-Path $root 'Resolve-IssueRequest.ps1'
$policyPath = Join-Path $root 'execution-profiles.json'
$policy = Get-Content -LiteralPath $policyPath -Raw | ConvertFrom-Json -Depth 20

if ($policy.schemaVersion -ne 1 -or $policy.requestTitlePrefix -cne '[build-test]' -or
    @($policy.allowedActors).Count -ne 1 -or $policy.allowedActors[0] -cne 'AXTRACK') {
    throw 'Unexpected request policy identity or actor scope.'
}
$profiles = @($policy.profiles.PSObject.Properties)
if ($profiles.Count -eq 0) { throw 'No registered repositories.' }
foreach ($repo in $profiles) {
    if ($repo.Name -cnotmatch '^AXTRACK/[A-Za-z0-9._-]+$') { throw 'Invalid repository name in policy.' }
    $entries = @($repo.Value.PSObject.Properties)
    if ($entries.Count -eq 0) { throw 'Repository without profiles.' }
    foreach ($entry in $entries) {
        if ($entry.Name -cnotmatch '^[a-z0-9-]+$' -or
            $entry.Value.runner -cnotmatch '^[A-Za-z0-9_/-]+[.]ps1$' -or
            $entry.Value.runner.StartsWith('/') -or
            $entry.Value.nodeVersion -notmatch '^\d+\.\d+\.\d+$') {
            throw ('Invalid runner metadata for {0}/{1}.' -f $repo.Name, $entry.Name)
        }
    }
}

# Fixtures only. Never fetch any source repository or run a resolved profile.
$temp = Join-Path ([IO.Path]::GetTempPath()) "build-tests-fixtures-$([guid]::NewGuid())"
$null = New-Item -ItemType Directory -Path $temp
$eventPath = Join-Path $temp 'event.json'
$outputPath = Join-Path $temp 'output.txt'
$sha = '0123456789abcdef0123456789abcdef01234567'
$body = "source_repository: AXTRACK/Codex`nsource_sha: $sha`nprofile: changed"

function Invoke-Fixture([string]$Actor, [string]$Title, [string]$Body, [string]$ExpectedError = '') {
    Remove-Item -LiteralPath $outputPath -ErrorAction SilentlyContinue
    @{ sender = @{ login = $Actor }; issue = @{ title = $Title; body = $Body } } |
        ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $eventPath -Encoding utf8
    $failure = $null
    try { & $resolver -EventPath $eventPath -PolicyPath $policyPath -OutputPath $outputPath }
    catch { $failure = $_ }
    if ($ExpectedError) {
        if ($null -eq $failure -or
            -not $failure.Exception.Message.StartsWith($ExpectedError, [StringComparison]::Ordinal) -or
            (Test-Path -LiteralPath $outputPath)) {
            throw "Fixture did not fail closed as expected: $ExpectedError"
        }
    } elseif ($null -ne $failure) { throw $failure }
}

try {
    Invoke-Fixture 'AXTRACK' '[build-test] synthetic' $body
    $resolved = @(Get-Content -LiteralPath $outputPath)
    $known = $policy.profiles.'AXTRACK/Codex'.changed
    $expected = @('source_repository=AXTRACK/Codex', "source_sha=$sha", 'profile=changed',
                  "runner=$($known.runner)", "node_version=$($known.nodeVersion)")
    if (($resolved -join "`n") -cne ($expected -join "`n")) { throw 'Unexpected resolved outputs.' }
    Invoke-Fixture 'fixture-user' '[build-test] synthetic' $body 'BUILD_TEST_ACTOR_NOT_ALLOWED:'
    Invoke-Fixture 'AXTRACK' 'ordinary issue' $body 'BUILD_TEST_TITLE_INVALID:'
    Invoke-Fixture 'AXTRACK' '[build-test] synthetic' ("source_repository: AXTRACK/Codex`nsource_sha: $sha") 'BUILD_TEST_REQUEST_FIELD_MISSING:'
    Invoke-Fixture 'AXTRACK' '[build-test] synthetic' ($body.Replace($sha, 'not-a-commit')) 'BUILD_TEST_SOURCE_SHA_INVALID:'
    Invoke-Fixture 'AXTRACK' '[build-test] synthetic' ($body.Replace('AXTRACK/Codex', 'AXTRACK/unregistered-fixture')) 'BUILD_TEST_SOURCE_REPOSITORY_NOT_ALLOWED:'
    Invoke-Fixture 'AXTRACK' '[build-test] synthetic' ($body.Replace('profile: changed', 'profile: unregistered-fixture')) 'BUILD_TEST_PROFILE_NOT_ALLOWED:'
    Write-Host 'PASS: request contract, policy shape, and seven synthetic fixtures.'
} finally { Remove-Item -LiteralPath $temp -Recurse -Force }
