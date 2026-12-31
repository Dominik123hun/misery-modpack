#!/bin/sh
# Needs the .NET SDK and mono.
set -e
cd "$(dirname "$0")"
cat > /tmp/CoreTests.csproj <<X
<Project Sdk="Microsoft.NET.Sdk"><PropertyGroup><OutputType>Exe</OutputType><TargetFramework>net48</TargetFramework><LangVersion>9.0</LangVersion><EnableDefaultCompileItems>false</EnableDefaultCompileItems><NoWarn>CS0649</NoWarn><AssemblyName>CoreTests</AssemblyName></PropertyGroup>
<ItemGroup><Compile Include="$PWD/*.cs;$PWD/../Core/*.cs" />
<EmbeddedResource Include="$PWD/../Templates/*.lua" LogicalName="template.%(Filename).lua" /><EmbeddedResource Include="$PWD/../../kit/*.lua" LogicalName="kit.%(Filename).lua" /><EmbeddedResource Include="$PWD/../../kit/LICENSE-ThirdParty.txt" LogicalName="kit.LICENSE-ThirdParty.txt" />
<Reference Include="System.Net.Http" /><Reference Include="System.IO.Compression" /><Reference Include="System.IO.Compression.FileSystem" /><Reference Include="System.Web.Extensions" />
<PackageReference Include="Microsoft.NETFramework.ReferenceAssemblies" Version="1.0.3" PrivateAssets="all" /></ItemGroup></Project>
X
mkdir -p /tmp/coretests && mv /tmp/CoreTests.csproj /tmp/coretests/
dotnet build /tmp/coretests/CoreTests.csproj -c Release --nologo -v q -o /tmp/coretests/out | grep -E 'error|Error' | sort -u
HOME=$(mktemp -d) mono /tmp/coretests/out/CoreTests.exe "$(cd ../..; pwd)"
