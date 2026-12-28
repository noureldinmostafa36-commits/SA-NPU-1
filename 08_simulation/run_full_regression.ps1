# PowerShell One-Click Full Simulation Regression Runner for SA-NPU-1
$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
python "$ScriptDir\run_full_regression.py"
