# PSScriptAnalyzer settings for the PowerShell scripts here, the counterpart of shellcheck. CI fails on an Error, a parse error included.
@{
    Severity = @('Error', 'ParseError')
}
