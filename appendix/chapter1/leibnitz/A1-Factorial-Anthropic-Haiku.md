---

Model: claude-haiku-4-5-20251001
InputTokens: 29
OutputTokens: 192
Price(Input): 0.8
Price(Output): 4
EstimatedCost(USD): 0.000791
StopReason: end_turn

---

```powershell
function Get-Factorial {
    param(
        [int]$Number
    )
    
    if ($Number -lt 0) {
        throw "Factorial is not defined for negative numbers"
    }
    
    if ($Number -eq 0 -or $Number -eq 1) {
        return 1
    }
    
    $result = 1
    for ($i = 2; $i -le $Number; $i++) {
        $result *= $i
    }
    
    return $result
}

# Test the function
Write-Host "5! = $(Get-Factorial 5)"
Write-Host "10! = $(Get-Factorial 10)"
Write-Host "0! = $(Get-Factorial 0)"
```
