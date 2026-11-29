BeforeAll {
    $script:publishScript = Join-Path $PSScriptRoot "../Publish-AvmTerraformPackages.ps1"
    Import-Module (Join-Path $PSScriptRoot "../avm-tf-to-ipm-module") -Force
}

Describe "Publish-AvmTerraformPackages" {
    BeforeEach {
        Mock Import-Module {}
        Mock Write-Log {}
        Mock Invoke-IpmHubPackageEnsurance {
            [PSCustomObject]@{ Failed = 0; Successful = 1; New = 1; Updated = 0; TotalProcessed = 1 }
        }
        Mock Update-PackageVersionState {}
        Mock Publish-ToIpm { [PSCustomObject]@{ Success = $true } }
        Mock Send-TeamsNotification {}
    }

    It "skips registration and publishing when the table is empty" {
        Mock Get-TableEntities {}

        & $script:publishScript -StagingDirectory $TestDrive -logicAppUrl "https://example.com" -LocalRun

        Should -Not -Invoke Invoke-IpmHubPackageEnsurance
        Should -Not -Invoke Update-PackageVersionState
        Should -Not -Invoke Publish-ToIpm
    }

    It "skips registration and publishing when there are no tested packages" {
        Mock Get-TableEntities {
            [PSCustomObject]@{ PartitionKey = "example"; RowKey = "1-0-0"; Status = "Published-tested" }
        }

        & $script:publishScript -StagingDirectory $TestDrive -logicAppUrl "https://example.com" -LocalRun

        Should -Not -Invoke Invoke-IpmHubPackageEnsurance
        Should -Not -Invoke Update-PackageVersionState
        Should -Not -Invoke Publish-ToIpm
        Should -Invoke Write-Log -ParameterFilter { $Message -eq "No tested packages to publish" }
    }

    It "registers and publishes tested packages" {
        Mock Get-TableEntities {
            [PSCustomObject]@{ PartitionKey = "example"; RowKey = "1-0-0"; Status = "Tested" }
        }
        New-Item -ItemType Directory -Path (Join-Path $TestDrive "example/1.0.0/build-for-ipm") -Force | Out-Null

        & $script:publishScript -StagingDirectory $TestDrive -logicAppUrl "https://example.com" -LocalRun

        Should -Invoke Invoke-IpmHubPackageEnsurance -Times 1 -Exactly -ParameterFilter {
            $Packages.Count -eq 1 -and $Packages[0].Name -eq "example"
        }
        Should -Invoke Publish-ToIpm -Times 1 -Exactly -ParameterFilter { $PackageName -eq "example" -and $Version -eq "1-0-0" }
        Should -Invoke Update-PackageVersionState -Times 1 -Exactly -ParameterFilter { $Status -eq "Publishing" }
        Should -Invoke Update-PackageVersionState -Times 1 -Exactly -ParameterFilter { $Status -eq "Published-tested" }
    }
}
