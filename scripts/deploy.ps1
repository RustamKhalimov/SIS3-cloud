
param(
    [string]$Region = "eu-central-1",
    [string]$FoundationStackName = "sis3-foundation",
    [string]$AppStackName = "sis3-app"
)

$ErrorActionPreference = "Stop"

function Check-Command {
    param([string]$Name)

    if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) {
        throw "$Name is not installed or is not available in PATH."
    }
}

function Get-StackStatus {
    param([string]$StackName)

    $status = aws cloudformation describe-stacks `
        --stack-name $StackName `
        --region $Region `
        --query "Stacks[0].StackStatus" `
        --output text 2>&1

    if ($LASTEXITCODE -ne 0) {
        throw "Cannot check CloudFormation stack '$StackName': $status"
    }

    return $status.Trim()
}

# Check required tools
Check-Command "aws"
Check-Command "docker"

Write-Host "Starting SIS3 deployment..." -ForegroundColor Cyan

# 1. Check Foundation Stack
$FoundationStatus = Get-StackStatus $FoundationStackName

Write-Host "Foundation Stack status: $FoundationStatus"

if ($FoundationStatus -notin @("CREATE_COMPLETE", "UPDATE_COMPLETE")) {
    throw "Foundation Stack is not in a stable state. Deployment stopped."
}

Write-Host "Foundation Stack exists. Skipping creation." -ForegroundColor Green

# 2. Get AWS account ID
$AccountId = aws sts get-caller-identity `
    --query Account `
    --output text `
    --region $Region

if ($LASTEXITCODE -ne 0 -or -not $AccountId) {
    throw "Could not retrieve AWS account ID."
}

# 3. Get ECR repository URI
$RepositoryUri = aws cloudformation describe-stacks `
    --stack-name $FoundationStackName `
    --region $Region `
    --query "Stacks[0].Outputs[?OutputKey=='OrdersRepositoryUri'].OutputValue | [0]" `
    --output text

if ($LASTEXITCODE -ne 0 -or -not $RepositoryUri -or $RepositoryUri -eq "None") {
    throw "Could not retrieve ECR repository URI."
}

# 4. Generate unique image tag
$ImageTag = "build-$(Get-Date -Format 'yyyyMMddHHmmss')"

Write-Host "Building Docker image: $ImageTag"

docker build -t "sis3-orders-api:$ImageTag" .

if ($LASTEXITCODE -ne 0) {
    throw "Docker image build failed."
}

# 5. Authenticate with Amazon ECR
Write-Host "Authenticating with Amazon ECR..."

$EcrPassword = aws ecr get-login-password --region $Region

if ($LASTEXITCODE -ne 0 -or -not $EcrPassword) {
    throw "Could not retrieve ECR password."
}

$EcrPassword | docker login `
    --username AWS `
    --password-stdin "$AccountId.dkr.ecr.$Region.amazonaws.com"

if ($LASTEXITCODE -ne 0) {
    throw "ECR login failed."
}

# 6. Tag and push Docker image
Write-Host "Pushing Docker image to ECR..."

docker tag "sis3-orders-api:$ImageTag" "${RepositoryUri}:$ImageTag"

if ($LASTEXITCODE -ne 0) {
    throw "Docker image tagging failed."
}

docker push "${RepositoryUri}:$ImageTag"

if ($LASTEXITCODE -ne 0) {
    throw "Docker image push failed."
}

# 7. Check Application Stack before preparing changes
$AppStatus = Get-StackStatus $AppStackName

Write-Host "Application Stack status: $AppStatus"

if ($AppStatus -notin @("CREATE_COMPLETE", "UPDATE_COMPLETE")) {
    throw "Application Stack is not in a stable state. Deployment stopped."
}

# 8. Prepare CloudFormation Change Set without executing it
Write-Host "Preparing CloudFormation Change Set..." -ForegroundColor Cyan

aws cloudformation deploy `
    --template-file "infra/app.yaml" `
    --stack-name $AppStackName `
    --region $Region `
    --capabilities CAPABILITY_IAM `
    --no-execute-changeset `
    --parameter-overrides `
        Environment=dev `
        FoundationStackName=$FoundationStackName `
        ImageTag=$ImageTag

if ($LASTEXITCODE -ne 0) {
    throw "CloudFormation Change Set preparation failed."
}

Write-Host ""
Write-Host "Change Set prepared successfully!" -ForegroundColor Green
Write-Host "Image tag: $ImageTag"
Write-Host "No CloudFormation changes have been executed yet."
