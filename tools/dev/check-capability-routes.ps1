using namespace System.Management.Automation.Language

# Read a JSON array of launcher sources. Parse them without running the launcher.
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)

function Get-RouteExpression($expression) {
    while ($expression -is [ParenExpressionAst] -or $expression -is [PipelineAst]) {
        if ($expression -is [ParenExpressionAst]) {
            $expression = $expression.Pipeline
        } else {
            $expression = $expression.GetPureExpression()
        }
    }
    return $expression
}

function Test-RouteSelector($expression, [string[]]$Names) {
    $expression = Get-RouteExpression $expression
    if ($expression -is [InvokeMemberExpressionAst] -and
        $expression.Member.Value -in @('ToLower', 'ToLowerInvariant') -and
        $expression.Arguments.Count -eq 0) {
        $expression = Get-RouteExpression $expression.Expression
    }
    return ($expression -is [VariableExpressionAst] -and $expression.VariablePath.UserPath -in $Names)
}

function Get-SwitchRoutes([SwitchStatementAst]$Switch) {
    if ($Switch.Flags -band ([SwitchFlags]::Regex -bor [SwitchFlags]::Wildcard -bor [SwitchFlags]::File)) {
        throw "Use literal switch routes at line $($Switch.Extent.StartLineNumber)."
    }
    foreach ($clause in $Switch.Clauses) {
        if ($clause.Item1 -isnot [StringConstantExpressionAst]) {
            throw "Use a literal switch label at line $($clause.Item1.Extent.StartLineNumber)."
        }
        [pscustomobject]@{ Name = $clause.Item1.Value.ToLowerInvariant(); Body = $clause.Item2 }
    }
}

function Get-ModeRoutes([StatementBlockAst]$Body, [string[]]$Names) {
    foreach ($node in $Body.FindAll({
        param($candidate)
        $candidate -is [SwitchStatementAst] -or $candidate -is [BinaryExpressionAst] -or
            $candidate -is [InvokeMemberExpressionAst]
    }, $false)) {
        if ($node -is [InvokeMemberExpressionAst]) {
            if ((Test-RouteSelector $node.Expression $Names) -and -not (Test-RouteSelector $node $Names)) {
                throw "Unsupported route selector method at line $($node.Extent.StartLineNumber)."
            }
            continue
        }
        if ($node -is [SwitchStatementAst]) {
            if (Test-RouteSelector $node.Condition $Names) {
                Get-SwitchRoutes $node | ForEach-Object Name
            }
            continue
        }
        $left = Test-RouteSelector $node.Left $Names
        $right = Test-RouteSelector $node.Right $Names
        if (-not ($left -or $right)) { continue }
        $operator = [string]$node.Operator
        if ($operator -in @('Ieq', 'Ceq') -and ($left -xor $right)) {
            $literal = if ($left) { $node.Right } else { $node.Left }
        } elseif ($left -and $operator -in @('Iin', 'Cin')) {
            $literal = $node.Right
        } elseif ($right -and $operator -in @('Icontains', 'Ccontains')) {
            $literal = $node.Left
        } else {
            throw "Unsupported route comparison at line $($node.Extent.StartLineNumber)."
        }
        # SafeGetValue resolves constant AST values and arrays without invoking them.
        try {
            $values = @($literal.SafeGetValue())
        } catch {
            throw "Use literal mode names at line $($literal.Extent.StartLineNumber)."
        }
        foreach ($value in $values) {
            if ($value -isnot [string]) {
                throw "Use literal mode names at line $($literal.Extent.StartLineNumber)."
            }
            $value.ToLowerInvariant()
        }
    }
}

$result = foreach ($source in ([Console]::In.ReadToEnd() | ConvertFrom-Json)) {
    $errors = $null
    $ast = [Parser]::ParseInput($source, [ref]$null, [ref]$errors)
    if ($errors.Count) { throw ($errors.Message -join [Environment]::NewLine) }
    $dispatch = @($ast.FindAll({
        param($node)
        $node -is [SwitchStatementAst] -and (Test-RouteSelector $node.Condition 'Command')
    }, $false))
    if ($dispatch.Count -ne 1) { throw 'Expected one public Command switch in the TDAT launcher.' }
    $commands = @(Get-SwitchRoutes $dispatch[0])
    $context = @($commands | Where-Object Name -eq 'context')
    $verify = @($commands | Where-Object Name -eq 'verify')
    if ($context.Count -ne 1 -or $verify.Count -ne 1) {
        throw 'Expected one context handler and one verify handler in the TDAT launcher.'
    }
    [pscustomobject]@{
        commands = @($commands.Name)
        context = @(Get-ModeRoutes $context[0].Body @('mode', 'Subcommand'))
        verify = @(Get-ModeRoutes $verify[0].Body @('sub', 'Subcommand'))
    }
}
ConvertTo-Json -InputObject @($result) -Compress
