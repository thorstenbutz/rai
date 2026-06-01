---

Model: claude-opus-4-6
InputTokens: 29
OutputTokens: 120
Price(Input): 15
Price(Output): 75
EstimatedCost(USD): 0.009435
StopReason: end_turn

---
```powershell
function Get-Factorial {
    param (
        [int]$n
    )

    if ($n -lt 0) {
        throw "Factorial is not defined for negative numbers."
    }

    if ($n -le 1) {
        return 1
    }

    $result = 1
    for ($i = 2; $i -le $n; $i++) {
        $result *= $i
    }

    return $result
}
```
