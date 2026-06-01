---

Model: claude-sonnet-4-6
InputTokens: 29
OutputTokens: 177
Price(Input): 3
Price(Output): 15
EstimatedCost(USD): 0.002742
StopReason: end_turn

---
```powershell
function Get-Factorial {
    param (
        [Parameter(Mandatory = $true)]
        [int]$Number
    )

    if ($Number -lt 0) {
        throw "Factorial is not defined for negative numbers."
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

# Example usage
$number = 5
$factorial = Get-Factorial -Number $number
Write-Host "Factorial of $number is: $factorial"
```
