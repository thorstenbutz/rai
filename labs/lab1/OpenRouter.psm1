<#
    ═══════════════════════════════════════════════════════════════════════
    Query the OpenRouter API (openrouter.ai)
    Exported adv. functions:
     - Get-OpenRouterAIModel
     - Invoke-OpenRouterAPI
    ═══════════════════════════════════════════════════════════════════════
#>
function Get-OpenRouterAIModel {
    <#
    .SYNOPSIS
        Queries the OpenRouter.ai API for available AI models and returns structured results.

    .DESCRIPTION
        Calls GET /api/v1/models with server-side filters (Category, OutputModality,
        SupportedParameter) and applies client-side filters (Filter, Free, MaxPromptCost).
        Results are returned as typed PSCustomObjects with pricing converted to per-1M-token values.

    .EXAMPLE
        # Free coding models, cheapest first
        Get-OpenRouterAIModel -ApiKey $key -Category programming -Free

    .EXAMPLE
        # All Claude models sorted by context length
        Get-OpenRouterAIModel -ApiKey $key -Filter 'claude' -SortBy ContextLength -SortDescending

    .EXAMPLE
        # Models under $1/1M input tokens that support tool calling
        Get-OpenRouterAIModel -ApiKey $key -SupportedParameter tools -MaxPromptCost 1.00

    .EXAMPLE
        # Free programming models, largest context first, formatted as table
        Get-OpenRouterAIModel -ApiKey $key -Category programming -Free -SortBy ContextLength -SortDescending |
            Format-Table Id, ContextLength, PromptCostPer1M, CompletionCostPer1M -AutoSize
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$ApiKey,

        ## --- Server-side filters (sent as query parameters) ---

        [ValidateSet(
            'programming', 'roleplay', 'marketing', 'technology',
            'science', 'translation', 'legal', 'finance',
            'health', 'trivia', 'academia'
        )]
        [string]$Category,

        [ValidateSet('text', 'image', 'audio', 'embeddings', 'all')]
        [string]$OutputModality = 'text',

        [ValidateSet(
            'temperature', 'top_p', 'top_k',
            'frequency_penalty', 'presence_penalty', 'repetition_penalty',
            'max_tokens', 'max_completion_tokens',
            'seed', 'stop', 'stream',
            'tools', 'tool_choice', 'logprobs',
            'top_logprobs', 'response_format', 'reasoning'
        )]
        [string]$SupportedParameter,

        ## --- Client-side filters ---

        [string]$Filter,

        [switch]$Free,

        [decimal]$MaxPromptCost,

        ## --- Sorting ---

        [ValidateSet(
            'Id', 'Name', 'Created', 'ContextLength',
            'PromptCostPer1M', 'CompletionCostPer1M'
        )]
        [string]$SortBy = 'Id',

        [switch]$SortDescending
    )

    ## Build query string with server-side filters
    $QueryParts = @("output_modalities=$OutputModality")
    if ($Category) { $QueryParts += "category=$Category" }
    if ($SupportedParameter) { $QueryParts += "supported_parameters=$SupportedParameter" }
    $QueryString = $QueryParts -join '&'

    $Headers = @{
        'Authorization' = "Bearer $ApiKey"
        'Content-Type'  = 'application/json'
    }
    $InvokeParams = @{
        Uri     = "https://openrouter.ai/api/v1/models?$QueryString"
        Method  = 'GET'
        Headers = $Headers
    }
    $Response = Invoke-RestMethod @InvokeParams

    ## Transform raw API objects into clean PSCustomObjects
    $Models = foreach ($Item in $Response.data) {
        ## Pricing values are per-token strings; convert to per-1M-token decimals
        $PromptCost = if ($Item.pricing.prompt) { [decimal]$Item.pricing.prompt * 1e6 } else { 0 }
        $CompletionCost = if ($Item.pricing.completion) { [decimal]$Item.pricing.completion * 1e6 } else { 0 }
        $RequestCost = if ($Item.pricing.request) { [decimal]$Item.pricing.request } else { 0 }
        $ImageCost = if ($Item.pricing.image) { [decimal]$Item.pricing.image } else { 0 }

        [PSCustomObject]@{
            Id                  = $Item.id
            Name                = $Item.name
            Description         = $Item.description
            Created             = if ($Item.created) {
                [DateTimeOffset]::FromUnixTimeSeconds($Item.created).DateTime
            }
            else { $null }
            ContextLength       = $Item.context_length
            MaxCompletionTokens = $Item.top_provider.max_completion_tokens
            Modality            = $Item.architecture.modality
            InputModalities     = ($Item.architecture.input_modalities -join ', ')
            OutputModalities    = ($Item.architecture.output_modalities -join ', ')
            Tokenizer           = $Item.architecture.tokenizer
            InstructType        = $Item.architecture.instruct_type
            PromptCostPer1M     = $PromptCost
            CompletionCostPer1M = $CompletionCost
            RequestCost         = $RequestCost
            ImageCost           = $ImageCost
            IsModerated         = $Item.top_provider.is_moderated
            SupportedParameters = ($Item.supported_parameters -join ', ')
        }
    }

    ## --- Apply client-side filters ---

    if ($Free) {
        $Models = $Models | Where-Object {
            $_.PromptCostPer1M -eq 0 -and $_.CompletionCostPer1M -eq 0
        }
    }
    if ($PSBoundParameters.ContainsKey('MaxPromptCost')) {
        $Models = $Models | Where-Object { $_.PromptCostPer1M -le $MaxPromptCost }
    }
    if ($Filter) {
        $Models = $Models | Where-Object {
            $_.Id -like "*$Filter*" -or
            $_.Name -like "*$Filter*" -or
            $_.Description -like "*$Filter*"
        }
    }

    ## --- Sort and return ---

    $SortParams = @{ Property = $SortBy }
    if ($SortDescending) { $SortParams['Descending'] = $true }
    $Models | Sort-Object @SortParams
}


function Invoke-OpenRouterAPI {
    <#
    .SYNOPSIS
        Sends a user message to OpenRouter chat completions and writes usage metadata plus assistant text.

    .DESCRIPTION
        Calls POST https://openrouter.ai/api/v1/chat/completions.
        Actual cost is read from the usage object returned by the API.

    .PARAMETER ApiKey
        OpenRouter API key (Bearer).

    .PARAMETER Model
        Model id for the request body (OpenRouter routing id).

    .PARAMETER Prompt
        User message text.

    .PARAMETER Path
        If set, writes pseudo YAML front matter, then assistant text.

    .PARAMETER MaxTokens
        max_tokens on the API request.

    .NOTES
        OpenRouter API: https://openrouter.ai/docs/api-reference/overview
        Per-request pricing reference: https://openrouter.ai/docs/pricing

    .LINK
        https://openrouter.ai/docs/api-reference/overview

    .LINK
        https://openrouter.ai/docs/pricing
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$ApiKey,

        # [ValidateSet('anthropic/claude-opus-4.6', 'anthropic/claude-sonnet-4.6', 'anthropic/claude-haiku-4.5')]
        [Parameter(Mandatory)]
        [string]$Model,

        [string]$Prompt = 'Create a simple PowerShell function that calculates the factorial of a given value.',

        [string]$Path,

        ## Provider may cap completion length.
        [ValidateRange(1, 16384)]
        [int]$MaxTokens = 4096
    )

    ## OpenRouter uses the OpenAI-compatible chat completions format
    $Body = @{
        model      = $Model
        max_tokens = $MaxTokens
        messages   = @(
            @{ role = 'user'; content = $Prompt }
        )
    } | ConvertTo-Json -Depth 5

    ## OpenRouter uses Bearer token auth; optional headers for app attribution
    $Headers = @{
        'Authorization' = ('Bearer ' + $ApiKey)
        'Content-Type'  = 'application/json'
        'HTTP-Referer'  = 'https://localhost'
    }

    $InvokeParams = @{
        Uri     = 'https://openrouter.ai/api/v1/chat/completions'
        Method  = 'POST'
        Headers = $Headers
        Body    = $Body
    }
    try {
        $Response = Invoke-RestMethod @InvokeParams -ErrorAction Stop
    }
    catch {
        $raw = $_.ErrorDetails.Message
        if ($raw) {
            try   { $err = $raw | ConvertFrom-Json }
            catch { $err = $null }
        }
        if ($err.error.message) {
            Write-Error -Message "OpenRouter API error: $($err.error.message) (code $($err.error.code))"
        }
        else {
            Write-Error -Message "OpenRouter request failed: $_"
        }
        return
    }

    ## Send complete response to information stream
    $Response | Out-String | Write-Information

    if (-not $Response.choices) {
        Write-Error -Message 'OpenRouter returned no choices.'
        return
    }

    $InputTokens  = $Response.usage.prompt_tokens
    $OutputTokens = $Response.usage.completion_tokens
    $Cost         = $Response.usage.cost

    $RawAssistantContent = $Response.choices[0].message.content
    if ($null -eq $RawAssistantContent) {
        $AssistantText = ''
    }
    elseif ($RawAssistantContent -is [string]) {
        $AssistantText = $RawAssistantContent
    }
    else {
        $AssistantText = (
            $RawAssistantContent |
            ForEach-Object -MemberName text
        ) -join ''
    }

    $metadata = [ordered]@{
        'Model'        = $Response.model
        'InputTokens'  = $InputTokens
        'OutputTokens' = $OutputTokens
        'Cost(USD)'    = if ($null -ne $Cost) { $Cost } else { 'N/A' }
        'StopReason'   = $Response.choices[0].finish_reason
    }

    if ($Response.choices[0].finish_reason -eq 'length') {
        Write-Warning -Message 'Output reached -MaxTokens; raise -MaxTokens or shorten the prompt for a complete answer.'
    }

    if ($Path) {
        ## Create frontmatter style info on top         
        "---`n" | Out-File -FilePath $Path -Encoding utf8         
        foreach ($key in $metadata.Keys) {
            $key + ': ' + $metadata[$key] | Out-File -FilePath $Path -Encoding utf8 -Append
        }
        "`n---" | Out-File -FilePath $Path -Encoding utf8 -Append
        $AssistantText | Out-File -FilePath $Path -Encoding utf8 -Append

    }
    else {
        "---`n" 
        foreach ($key in $metadata.Keys) {
            $key + ': ' + $metadata[$key]
        }
        "`n---"
        $AssistantText 
    }
}

Export-ModuleMember -Function 'Get-OpenRouterAIModel', 'Invoke-OpenRouterAPI'