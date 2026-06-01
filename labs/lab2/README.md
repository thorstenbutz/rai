# Lab 2: AzureLab Deployment

## Prerequisites

You should use an "aigentic IDE" in this lab. Choose whatever you like:

- VS Code + GitHub Copilot
- Cursor
- Windsurf
- Antigravity
- etc.

We assume you have already cloned the workshop repository. Open the local copy
in your aigentic IDE and navigate to the **`lab2`** folder.

> [!WARNING]
> **Mind the gap:** The `AzureLab-1.ps1` demo script used below creates three
> Azure VMs, each with a distinct public IP address. Public IPs in Azure are
> expensive. Deploying this way could result in the following output:
>
> ```powershell
> Get-AzPublicIpAddress | Select-Object -Property ResourceGroupName, Location, IpAddress
>
> ResourceGroupName Location   IpAddress
> ----------------- --------   ---------
> rg-fra-lab        westeurope 108.142.160.168
> rg-fra-lab        westeurope 52.136.220.223
> rg-fra-lab        westeurope 52.157.196.20
> ```

---

## Step 1: Optimize costs (1st try)

Open the script [`AzureLab-1.ps1`](AzureLab-1.ps1) in the `lab2` folder. **Do
NOT execute it yet!** This script will create three Azure VMs without any
special configuration.

Use the chat window and ask for an enhanced version of this script:

- [ ] Use **Plan** mode.
- [ ] Ask the AI for a more cost-effective version of this script; ask for
      suggestions and feedback on how effective it is.
- [ ] Review the AI's suggestions.

---

## Step 2: Optimize costs (2nd try)

Repeat the previous task. Provide the AutomatedLab sources as a reference —
simply drop the following URI into the chat box:
<https://github.com/automatedlab/automatedlab>

- [ ] Ask for cost improvements related to the techniques AutomatedLab uses.
- [ ] If you receive promising suggestions, ask for an updated script.
- [ ] Switch to **Agent** mode upon request and name the script
      **`AzureLab-2.ps1`**.

---

## Step 3: Roles in AutomatedLab

Now you might have an optimized version of the basic lab setup. Let's make it
even more useful. A *role* in AutomatedLab is a code snippet attached to a VM
definition that triggers an installation routine after the OS is up. For
example:

- **DC** (Domain Controller) — promotes a server to an AD DS domain controller.
- **WebServer** — adds the IIS (Internet Information Server) feature to a
  Windows server.
- etc.

Let's fine-tune our basic script.

- [ ] Use **Plan** mode.
- [ ] Ask the AI to design an updated version of the script:
  - Promote `fra-dc1` to a domain controller for `adatum.com`.
  - Join `fra-sv1` and `fra-cl1` to the new domain.
- [ ] Review the AI's drafts: does AutomatedLab influence the design of the
      script?
- [ ] Does AutomatedLab's platform-agnostic approach make sense in the context
      of Azure? Are there more effective approaches in Azure? **Ask the AI!**
- [ ] *Optional:* If time permits, have an updated version of the script
      created that implements the desired changes for a future lab
      environment. Name it **`AzureLab-3.ps1`**.

---

## Step 4: Extract a role *(if time permits!)*

AutomatedLab contains roles for Certificate Authorities (CA): **`CARoot`** and
**`CASubordinate`**.

Imagine you want to create a CA in a lab environment on an existing machine.

- [ ] Use **Plan** mode again.
- [ ] Ask the AI to extract the necessary code snippets from AutomatedLab
      as-is.
- [ ] Switch to **Agent** mode and let the AI generate the script
      **`CreateCA.ps1`**.
- [ ] Ask the AI for improvements to the extracted code for your use case.


<details>
<summary>💡 Hint: example prompts</summary>

- Analyze the script `labs/lab2/AzureLab-1.ps1` and try to optimize it for cost.
- Check out <https://github.com/AutomatedLab/AutomatedLab/> and see if there are hints for making things even cheaper.
- If we implement the suggestions, how could you estimate the savings?

</details>
