$entry = Join-Path $PSScriptRoot '../share/Shuttle/shuttle.cmake'
if (-not (Test-Path -LiteralPath $entry -PathType Leaf)) {
    $entry = Join-Path $PSScriptRoot '../shuttle.cmake'
}

# Match shuttle.cmd, which runs the first cmake on PATH.
$cmake = Get-Command cmake -CommandType Application -ErrorAction Stop | Select-Object -First 1
try {
    & $cmake.Source -P $entry -- @args
} catch {
    # A failed start leaves $LASTEXITCODE unset or stale.
    Write-Error -ErrorRecord $_
    exit 1
}
exit $LASTEXITCODE
