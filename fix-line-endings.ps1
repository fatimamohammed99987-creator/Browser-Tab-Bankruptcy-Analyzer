$files = @(
    "contracts\stackoverflow-solution-archaeology.clar",
    "contracts\article-hoarding-guilt-metrics.clar"
)

foreach ($file in $files) {
    $content = Get-Content $file -Raw
    $content = $content -replace "`r`n", "`n"
    [System.IO.File]::WriteAllText((Resolve-Path $file).Path, $content)
    Write-Host "Fixed line endings in $file"
}
