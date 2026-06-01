Import-Module -Name .\codeQuality\CodeQuality.psd1 -Force

$root = git rev-parse --show-toplevel
$outoutPath = Join-Path -Path $root -ChildPath output
if (-not (Test-Path -Path $outoutPath -PathType Container)) {
    Write-Error "Output path '$outoutPath' does not exist. Please run GenerateCodeFiles.ps1 first to create the code files." -Category NotFound
    return
}

$pattern = '^.*?-(?<iteration>\d+)-(?<model>.+)\.(?<extension>\w+)$'

$files = Get-ChildItem -Path $outoutPath -File
$total = $files.Count
Write-Host "Scoring $total code file(s) from '$outoutPath'..." -ForegroundColor Cyan

$index = 0
$global:codeQualityResult = $files | ForEach-Object {
    $index++
    $percent = [math]::Round(($index / [math]::Max($total, 1)) * 100)
    Write-Progress -Activity 'Assessing code quality' `
        -Status "[$index/$total] $($_.Name)" `
        -PercentComplete $percent
    Write-Verbose "Scoring '$($_.Name)' ($index of $total)"

    $_.FullName -match $pattern | Out-Null
    $r = Invoke-CodeQuality -Path $_.FullName
    Write-Verbose "  -> $($matches['model']) iteration $($matches['iteration']): overall $($r.OverallScore)"

    $row = [ordered]@{
        Model   = $matches['model']
        Iteration = [int]$matches['iteration']
        Overall = $r.OverallScore
    }
    foreach ($c in $r.Categories) { $row[$c.Category] = if ($null -eq $c.Score) { 'n/a' } else { $c.Score } }
    [pscustomobject]$row
} | Sort-Object Overall -Descending

Write-Progress -Activity 'Assessing code quality' -Completed
Write-Host "Done. Scored $total file(s); results in `$codeQualityResult." -ForegroundColor Green

$codeQualityResult | Sort-Object -Property Model, Iteration | Format-Table