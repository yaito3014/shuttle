$entry = Join-Path $PSScriptRoot '../share/Shuttle/shuttle.cmake'
if (-not (Test-Path -LiteralPath $entry -PathType Leaf)) {
    $entry = Join-Path $PSScriptRoot '../shuttle.cmake'
}

$cmake = Get-Command cmake -CommandType Application -ErrorAction Stop
& $cmake.Source -P $entry -- @args
exit $LASTEXITCODE
