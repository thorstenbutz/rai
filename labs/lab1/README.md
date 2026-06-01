# Lab 1: about_Token_Usage

## Prerequisites

We assume you have an account for the [openrouter.ai](https://openrouter.ai/) platform. There, you can generate an API key to use in the code snippets below.

> [!NOTE]
> You can, of course, use any provider with whom you may already have an account (and an API key). The code examples below can be adapted to many providers with minor changes, as they typically follow the same standards.

### Clone the workshop repository

```powershell
git clone 'https://github.com/thorstenbutz/rai'
Set-Location -Path 'lab1'
```

## Step 1: First contact

These are the basic steps for getting in touch with the platform.

- [ ] Save the code snippet below into a file: `FirstContact.ps1`
- [ ] Add your own API key to the newly created script file.
- [ ] Execute the script!

```powershell
###########################################################################
## First contact: Get in touch with the OpenRouter-API
## https://openrouter.ai/docs/quickstart#using-the-openrouter-api-directly
###########################################################################

## Variables => Add your API key here!
[string]$ApiKey  = ''
[string]$Model   = 'openrouter/free'
[int]$MaxTokens  = 4096
[string]$Prompt  = 'Create a simple PowerShell function that calculates the factorial of a given value.'

## OpenRouter uses the OpenAI-compatible chat completions format
$Body = @{
    model      = $Model
    max_tokens = $MaxTokens
    messages   = @(
        @{ role = 'user'; content = $Prompt }
    )
} | ConvertTo-Json -Depth 5

## Bearer token auth; optional headers for app attribution
$Headers = @{
    'Authorization' = ('Bearer ' + $ApiKey)
    'Content-Type'  = 'application/json'
    'HTTP-Referer'  = 'https://localhost'
}

## Splatting the parameters
$InvokeParams = @{
    Uri     = 'https://openrouter.ai/api/v1/chat/completions'
    Method  = 'POST'
    Headers = $Headers
    Body    = $Body
}
$Response = Invoke-RestMethod @InvokeParams

[PSCustomObject]@{
    Model             = $Response.model
    PromptTokens      = $Response.usage.prompt_tokens
    CompletionTokens  = $Response.usage.completion_tokens
    TotalTokens       = $Response.usage.total_tokens
    Cost              = $Response.usage.cost
    Content           = $Response.choices[0].message.content
    Raw               = $Response
}
```

## Step 2: Compare price / performance / result

You can find a demo module in the `lab1` folder containing two cmdlets in `OpenRouter.psm1`:

- `Get-OpenRouterAIModel`
- `Invoke-OpenRouterAPI`

These cmdlets allow you to easily compare the language models on offer. The code below is intended to inspire useful experiments with the demo module.

- [ ] Provide an API key, as usual.
- [ ] Load the demo module `OpenRouter.psm1`.
- [ ] Query available AI models.
- [ ] Define your own custom prompt.
- [ ] Send requests to various AI models. Review the responses. Review **token usage** and **costs**.

**Demo code (for inspiration)**

```powershell
## Define API key
$apiKeyOpenRouterAI = ''

## Import lab functions
Set-Location -Path '.\lab1'
Import-Module -Name '.\OpenRouter.psm1'

## Get supported AI models
$openRouterAIModels = Get-OpenRouterAIModel -ApiKey $apiKeyOpenRouterAI -OutputModality 'text'
$openRouterAIModels.Count
$openRouterAIModels | Sort-Object -Property PromptCostPer1M | Format-Table -Property 'Id', '*cost*'
$openRouterAIModels | Out-GridView -PassThru

## Get free AI models for programming
$openRouterFreeAIModels = Get-OpenRouterAIModel -ApiKey $apiKeyOpenRouterAI -Free -Category programming
$openRouterFreeAIModels | Select-Object -Property ID, ContextLength, MaxCompletionTokens, Description

## Pick a FREE model
$favAIModel = 'openrouter/free'

## Or pick a PAID model
## $favAIModel = 'openrouter/auto'

## Choose your prompt
[string]$prompt = @'
PowerShell expert.
Create a simple PowerShell function that calculates the factorial of a given value.
Code only.
'@

$response = Invoke-OpenRouterAPI -ApiKey $apiKeyOpenRouterAI -Model $favAIModel -Prompt $prompt
$response
```

> [!TIP]
> Once you have topped up your account with a (small) amount, you can also try out the paid models. There is an important trick to know: [crediting your account with at least $10 increases the daily free-model quota from 50 to 1,000 requests — a 20× improvement](https://openrouter.ai/docs/faq#api-technical-specifications). This is NOT an advertisement, just a heads-up.

## Step 3 (optional)

Do you use another AI provider? Maybe Anthropic, OpenAI, Microsoft, etc. Do you think you can adapt our "First contact" snippet from Step 1 to query your custom provider? If time permits: try it!
