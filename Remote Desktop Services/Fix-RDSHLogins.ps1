function Send-MailMessage2
{
   param (
      [Parameter(Mandatory=$True)]
      [string]$From,
      [Parameter(Mandatory=$True)]
      [string[]]$To,
      [string[]]$CC,
      [string[]]$Bcc,
      [string[]]$ReplyTo,
      [string]$Subject,
      [string]$Body,
      [bool]$BodyAsHtml = $False,
      [Net.Mail.MailPriority]$Priority = [Net.Mail.MailPriority]::Normal,
      [Parameter(Mandatory=$True)]
      [string]$SmtpServer,
      [string]$Password,
      [bool]$UseSsl = $False,
      [bool]$UseDefaultCredentials = $True,
      [int]$Port = 25
   )
   
   $Message = [Net.Mail.MailMessage]::new()
   $Message.From = $From
   if ($To)
   {
      foreach ($_ in $To)
      {
         $Message.To.Add($_)
      }
   }
   $Message.Subject = $Subject
   $Message.Body = $Body
   if ($Cc)
   {
      foreach ($_ in $CC)
      {
         $Message.CC.Add($_)
      }
   }
   if ($Bcc)
   {
      foreach ($_ in $Bcc)
      {
         $Message.Bcc.Add($_)
      }
   }
   if ($ReplyTo)
   {
      foreach ($_ in $ReplyTo)
      {
         $Message.ReplyToList.Add($_)
      }
   }
   $Message.IsBodyHTML = $BodyAsHtml
   $Message.Priority = $Priority
   $SMTP = [Net.Mail.SmtpClient]::new($SmtpServer)
   if (-not $UseDefaultCredentials)
   {
      $SMTP.UseDefaultCredentials = $UseDefaultCredentials
      $SMTP.Credentials = [Net.NetworkCredential]::new($From, $Password)
   }
   $SMTP.EnableSsl = $UseSsl
   $SMTP.Port = $Port
   try
   {
      $SMTP.Send($Message)
   }
   catch
   {
      throw $_.Exception.Message
   }
}

$ErrorLogPath = "$PSScriptRoot\errors.txt"

$SMTPServer = 'mail.example.com'
$SMTPUser = 'powershell@example.com'
$SMTPPassword = ''

$SendMailArguments = @{
   SmtpServer  = $SMTPServer;
   Port        = 587;
   UseSsl      = $true;
   UseDefaultCredentials = $false;
   From        = $SMTPUser;
   Password    = $SMTPPassword;
   To          = [string]::Empty;
   Cc          = [string]::Empty;
   Subject     = 'Problem with RD Session Host';
   BodyAsHtml  = $true;
   Body        = [string]::Empty;
   Priority    = [Net.Mail.MailPriority]::High
}

$Query = @"
SELECT [Server].[Name] AS [SessionHost]
      ,[Pool].[Alias] AS [CollectionName]
      ,[State]
      ,[ConnectionBroker].[Name] AS [ConnectionBroker]
  FROM [RDCms].[rds].[RoleRdsh]
  LEFT OUTER JOIN [Server] ON [RoleRdsh].[ServerId] = [Server].[Id]
  LEFT OUTER JOIN [Pool] ON [RoleRdsh].[PoolId] = [Pool].[Id]
  LEFT OUTER JOIN [Environment] ON [Server].[Name] = [Environment].[Name]
  LEFT OUTER JOIN [ConnectionBroker] ON [Environment].[CbId] = [ConnectionBroker].[Id]
"@

if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator))
{
    Get-Date | Out-File -FilePath $ErrorLogPath -Append
    'Need Administrative permissions' | Out-File -FilePath $ErrorLogPath -Append
    exit 1
}

try
{
   $sqlConn = 'server=\\.\pipe\MICROSOFT##WID\tsql\query;database=RDCms;trusted_connection=true;'
   $conn = [System.Data.SqlClient.SqlConnection]::new($sqlConn)
   $conn.Open()
   $sqlCmd = $conn.CreateCommand()
   $sqlCmd.CommandText = $Query
   $rdr = $sqlCmd.ExecuteReader()
   $dt = [System.Data.DataTable]::new()
   $dt.Load($rdr)
   $conn.Close()
   $dt.Where({$_.State -eq 8}) | % {
      $SendMailArguments.Body = @"
Server $($_.SessionHost) is in state 8. Disabling and enabling logins to `"correct`" the issue.
"@
      Send-MailMessage2 @SendMailArguments
      Set-RDSessionHost -ConnectionBroker $_.ConnectionBroker -SessionHost $_.SessionHost -NewConnectionAllowed No
      Start-Sleep -Seconds 5
      Set-RDSessionHost -ConnectionBroker $_.ConnectionBroker -SessionHost $_.SessionHost -NewConnectionAllowed Yes
      Start-Sleep -Seconds 1
      Get-RDSessionHost -ConnectionBroker $_.ConnectionBroker -CollectionName $_.CollectionName | where {$_.SessionHost -eq $_.SessionHost -and $_.NewConnectionAllowed -eq 'No'} | % {
         $SendMailArguments.Body = @"
Repair failed for server $($_.SessionHost).
"@
         Send-MailMessage2 @SendMailArguments
      }
   }
}
catch
{
   Get-Date | Out-String | Out-File -FilePath $ErrorLogPath -Append
   'ERROR:' | Out-File -FilePath $ErrorLogPath -Append
   $_ | Out-File -FilePath $ErrorLogPath -Append
}
