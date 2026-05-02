# Intune Reporting Framework

A self-hosted for Intune reporting, built on PowerShell + Microsoft Graph API.

---

## What it covers

| Module       | What it pulls                                                             |
|--------------|---------------------------------------------------------------------------|
| **Devices**  | Full device inventory — OS, hardware, storage, sync status                |
| **Compliance** | Per-device compliance state with failing policy breakdown               |
| **Patches**  | OS version, patch status assessment, stale sync detection                |
| **Apps**     | Detected apps, managed apps, zero-usage (license waste) flagging         |
| **Policies** | All config/compliance/catalog policies + automatic JSON backup            |

---

## Prerequisites

- PowerShell 7+ (recommended) or Windows PowerShell 5.1
- An **Azure App Registration** with the following **Application** permissions granted and admin consented:
  - `DeviceManagementManagedDevices.Read.All`
  - `DeviceManagementConfiguration.Read.All`
  - `DeviceManagementApps.Read.All`
  - `DeviceManagementRBAC.Read.All`
- For Excel output: `Install-Module ImportExcel -Scope CurrentUser`

---

## Setup

### 1. Create the App Registration

1. Go to **Azure Portal** → **Azure Active Directory** → **App registrations** → **New registration**
2. Name it something like `Intune-Reporting`
3. Go to **API permissions** → Add the permissions listed above → **Grant admin consent**
4. Go to **Certificates & secrets** → Create a **Client secret** → copy the value

### 2. Configure

```bash
cp Config\config.example.json Config\config.json
```

Edit `Config\config.json` and fill in:
- `TenantId` — your Azure AD tenant ID (found in Azure AD overview)
- `ClientId` — the App Registration's Application (client) ID
- `ClientSecret` — the secret value you created

### 3. Run

```powershell
# All reports, HTML output
.\Run-IntuneReport.ps1 -Report All -OutputFormat HTML

# Compliance report only, send Teams alert
.\Run-IntuneReport.ps1 -Report Compliance -SendTeamsAlert

# Specific reports, Excel output
.\Run-IntuneReport.ps1 -Report Devices,Apps -OutputFormat Excel

# Console output (default)
.\Run-IntuneReport.ps1 -Report Patches
```

---

## Folder Structure

```
IntuneReporting/
├── Run-IntuneReport.ps1          ← Main runner
├── Config/
│   ├── config.example.json       ← Template — copy to config.json
│   └── config.json               ← Your settings (gitignored)
├── Modules/
│   ├── Auth.ps1                  ← Token acquisition
│   ├── GraphHelpers.ps1          ← API helpers (pagination, retry)
│   ├── Output.ps1                ← Console / HTML / Excel / Teams
│   └── Reports/
│       ├── Devices.ps1
│       ├── Compliance.ps1
│       ├── Patches.ps1
│       ├── Apps.ps1
│       └── Policies.ps1
├── Reports/                      ← Generated report output
└── PolicyBackups/                ← Auto-generated JSON policy backups
```

---

## Scheduling

Run automatically via Windows Task Scheduler or as a scheduled pipeline in GitHub Actions / Azure DevOps:

```powershell
# Example Task Scheduler action
powershell.exe -NonInteractive -File "C:\IntuneReporting\Run-IntuneReport.ps1" -Report All -OutputFormat HTML -SendTeamsAlert
```

---

## Adding a new report module

1. Create `Modules\Reports\MyReport.ps1`
2. Define a function named `Get-MyReportReport`
3. Run with `-Report MyReport`

The framework will auto-discover and call it.

---

## Roadmap (next sections to build)

- [ ] **Warranty** — Dell/HP/Lenovo warranty lookups via vendor APIs
- [ ] **Department filtering** — segment by Entra ID group/department attribute
- [ ] **Trend tracking** — snapshot history to SQLite or CSV for week-on-week comparison
- [ ] **Power BI push** — streaming dataset for live dashboards
- [ ] **ServiceNow integration** — auto-create incidents for non-compliant devices
