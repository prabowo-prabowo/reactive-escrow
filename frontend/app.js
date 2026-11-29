// ReactiveEscrow frontend logic (ethers v6 + MetaMask).
// Reads config.js (addresses, ABIs). No build step.
(function () {
  "use strict";
  const CFG = window.REACTIVE_ESCROW_CONFIG;
  const DECISION = ["PENDING", "RELEASE", "REFUND"];
  const STATUS = ["Open", "Settled"];
  const OUTCOME = ["None", "Released", "Refunded"];

  const $ = (id) => document.getElementById(id);
  const logBox = $("log");
  function log(msg) {
    const line = "[" + new Date().toISOString().slice(11, 19) + "] " + msg + "\n";
    logBox.textContent += line;
    logBox.scrollTop = logBox.scrollHeight;
  }
  function short(addr) {
    return addr ? addr.slice(0, 6) + "…" + addr.slice(-4) : "—";
  }
  function escrowLink(hash) {
    return CFG.baseSepolia.explorer + "/tx/" + hash;
  }

  let provider = null;
  let signer = null;
  let account = null;
  let escrow = null;
  let usdc = null;

  const baseProvider = new ethers.JsonRpcProvider(CFG.baseSepolia.rpcUrl);
  const lasnaProvider = new ethers.JsonRpcProvider(CFG.lasna.rpcUrl);

  function configured() {
    return CFG.baseSepolia.escrow && CFG.baseSepolia.mockUsdc && CFG.lasna.watcher;
  }

  async function refreshWatcher() {
    const box = $("watcherBox");
    if (!CFG.lasna.watcher) {
      box.innerHTML = '<span class="muted">Watcher not deployed yet — address will appear here after deployment.</span>';
      return;
    }
    try {
      const watcher = new ethers.Contract(CFG.lasna.watcher, window.WATCHER_ABI, lasnaProvider);
      const [watched, paused, cron, gasLimit, openCount, bal] = await Promise.all([
        watcher.escrow(),
        watcher.paused(),
        watcher.cronSubscribed(),
        watcher.callbackGasLimit(),
        watcher.openCount(),
        lasnaProvider.getBalance(CFG.lasna.watcher),
      ]);
      box.innerHTML =
        "<b>Watcher</b><span class='addr'><a href='" + CFG.lasna.explorer + "/address/" + CFG.lasna.watcher + "' target='_blank'>" + CFG.lasna.watcher + "</a></span>" +
        "<b>Watching escrow</b><span class='addr'>" + watched + "</span>" +
        "<b>lREACT balance</b><span>" + ethers.formatEther(bal) + " lREACT (pays for reactive txs)</span>" +
        "<b>Paused</b><span>" + paused + "</span>" +
        "<b>Cron1000 subscribed</b><span>" + cron + " (~17 min sweep)</span>" +
        "<b>Callback gas limit</b><span>" + gasLimit.toString() + "</span>" +
        "<b>Tracked escrows</b><span>" + openCount.toString() + "</span>";
    } catch (e) {
      box.innerHTML = '<span class="muted">Could not read watcher: ' + (e && e.message ? e.message : e) + "</span>";
    }
  }

  async function refreshBalance() {
    if (!account || !usdc) return;
    try {
      const bal = await usdc.balanceOf(account);
      $("balanceLine").textContent = "My mUSDC: " + ethers.formatUnits(bal, 6);
    } catch (e) { /* ignore */ }
  }

  async function loadEscrows() {
    const list = $("escrowList");
    if (!escrow) { list.innerHTML = '<p class="muted">Escrow contract not configured yet.</p>'; return; }
    try {
      const n = Number(await escrow.nextId());
      if (n === 0) { list.innerHTML = '<p class="muted">No escrows yet. Create the first one above.</p>'; return; }
      let html = "";
      for (let id = n - 1; id >= 0; id--) {
        const e = await escrow.escrows(id);
        const d = Number(await escrow.decision(id));
        const elapsed = Number(await escrow.elapsedHours(id));
        const isClient = account && account.toLowerCase() === e.client.toLowerCase();
        const isWorker = account && account.toLowerCase() === e.worker.toLowerCase();
        const isArbiter = account && account.toLowerCase() === e.arbiter.toLowerCase();
        const isParty = isClient || isWorker || isArbiter;
        const settled = Number(e.status) === 1;
        const decClass = d === 1 ? "release" : d === 2 ? "refund" : "pending";
        html += '<div class="card"><div class="row" style="justify-content:space-between">' +
          "<b>Escrow #" + id + "</b>" +
          '<span><span class="pill ' + decClass + '">' + DECISION[d] + "</span> " +
          (settled ? '<span class="pill settled">' + OUTCOME[Number(e.outcome)] + "</span>" : "") + "</span></div>" +
          '<table><tr><th>Client</th><td class="addr">' + e.client + (isClient ? " (you)" : "") + '</td></tr>' +
          '<tr><th>Worker</th><td class="addr">' + e.worker + (isWorker ? " (you)" : "") + '</td></tr>' +
          '<tr><th>Arbiter</th><td class="addr">' + e.arbiter + (isArbiter ? " (you)" : "") + '</td></tr>' +
          '<tr><th>Amount</th><td>' + ethers.formatUnits(e.amount, 6) + ' mUSDC</td></tr>' +
          '<tr><th>Deadline</th><td>' + e.deadlineHours.toString() + 'h · elapsed ' + elapsed + 'h · created ' + new Date(Number(e.createdAt) * 1000).toLocaleString() + '</td></tr>' +
          '<tr><th>Delivered</th><td>' + e.delivered + '</td></tr>' +
          '<tr><th>Votes (release?)</th><td>client ' + (e.clientVoted ? String(e.clientVote) : "—") +
          " · worker " + (e.workerVoted ? String(e.workerVote) : "—") +
          " · arbiter " + (e.arbiterVoted ? String(e.arbiterVote) : "—") + "</td></tr></table>" +
          '<div class="row" style="margin-top:10px">' +
          '<button data-act="deliver" data-id="' + id + '" ' + (settled || !isWorker || e.delivered ? "disabled" : "") + '>Submit deliverable</button>' +
          '<button data-act="vote-release" data-id="' + id + '" class="ok" ' + (settled || !isParty ? "disabled" : "") + '>Vote release</button>' +
          '<button data-act="vote-refund" data-id="' + id + '" class="warn" ' + (settled || !isParty ? "disabled" : "") + '>Vote refund</button>' +
          '<button data-act="settle" data-id="' + id + '" class="ghost" ' + (settled || d === 0 ? "disabled" : "") + '>Settle (manual fallback)</button>' +
          "</div></div>";
      }
      list.innerHTML = html;
      list.querySelectorAll("button[data-act]").forEach((btn) => {
        btn.addEventListener("click", () => onEscrowAction(btn.dataset.act, Number(btn.dataset.id), btn));
      });
    } catch (e) {
      list.innerHTML = '<p class="muted">Could not load escrows: ' + (e && e.message ? e.message : e) + "</p>";
    }
  }

  async function onEscrowAction(act, id, btn) {
    if (!signer || !escrow) return;
    btn.disabled = true;
    try {
      let tx;
      if (act === "deliver") tx = await escrow.submitDeliverable(id);
      else if (act === "vote-release") tx = await escrow.vote(id, true);
      else if (act === "vote-refund") tx = await escrow.vote(id, false);
      else if (act === "settle") tx = await escrow.settle(id);
      log(act + " #" + id + " sent: " + tx.hash + " — " + escrowLink(tx.hash));
      const rc = await tx.wait();
      log(act + " #" + id + " confirmed in block " + rc.blockNumber + ".");
      await loadEscrows();
      await refreshWatcher();
    } catch (e) {
      log(act + " #" + id + " FAILED: " + (e && e.message ? e.message.split("\n")[0] : e));
    } finally {
      btn.disabled = false;
    }
  }

  async function connect() {
    if (!window.ethereum) {
      log("No wallet found. Install MetaMask and add Base Sepolia (chain 84532).");
      return;
    }
    try {
      provider = new ethers.BrowserProvider(window.ethereum);
      await provider.send("eth_requestAccounts", []);
      const net = await provider.getNetwork();
      if (Number(net.chainId) !== CFG.baseSepolia.chainId) {
        try {
          await window.ethereum.request({ method: "wallet_switchEthereumChain", params: [{ chainId: CFG.baseSepolia.chainIdHex }] });
        } catch (e) {
          await window.ethereum.request({
            method: "wallet_addEthereumChain",
            params: [{ chainId: CFG.baseSepolia.chainIdHex, chainName: "Base Sepolia", nativeCurrency: { name: "Sepolia Ether", symbol: "ETH", decimals: 18 }, rpcUrls: [CFG.baseSepolia.rpcUrl], blockExplorerUrls: [CFG.baseSepolia.explorer] }],
          });
        }
        provider = new ethers.BrowserProvider(window.ethereum);
      }
      signer = await provider.getSigner();
      account = await signer.getAddress();
      $("accountLine").textContent = "Connected: " + account + " (Base Sepolia)";
      log("Connected " + account);
      if (configured()) {
        escrow = new ethers.Contract(CFG.baseSepolia.escrow, window.REACTIVE_ESCROW_ABI, signer);
        usdc = new ethers.Contract(CFG.baseSepolia.mockUsdc, window.MOCK_USDC_ABI, signer);
        $("createBtn").disabled = false;
        $("mintBtn").disabled = false;
        // Prefill worker/arbiter with own address for a quick demo.
        if (!$("workerInput").value) $("workerInput").value = account;
        if (!$("arbiterInput").value) $("arbiterInput").value = account;
        await refreshBalance();
        await loadEscrows();
      } else {
        log("Contracts not deployed yet — connect works, but actions are disabled until addresses are configured.");
      }
    } catch (e) {
      log("Connect failed: " + (e && e.message ? e.message.split("\n")[0] : e));
    }
  }

  async function createEscrow() {
    if (!signer || !escrow || !usdc) return;
    const worker = $("workerInput").value.trim();
    const arbiter = $("arbiterInput").value.trim();
    const amount = ethers.parseUnits($("amountInput").value || "0", 6);
    const deadline = Number($("deadlineInput").value);
    if (!ethers.isAddress(worker) || !ethers.isAddress(arbiter) || amount <= 0n || !(deadline >= 1 && deadline <= 255)) {
      log("Create: check worker/arbiter addresses, amount > 0, deadline 1–255h.");
      return;
    }
    const btn = $("createBtn");
    btn.disabled = true;
    try {
      const allowance = await usdc.allowance(account, CFG.baseSepolia.escrow);
      if (allowance < amount) {
        log("Approving " + ethers.formatUnits(amount, 6) + " mUSDC…");
        const atx = await usdc.approve(CFG.baseSepolia.escrow, amount);
        await atx.wait();
        log("Approve confirmed: " + atx.hash);
      }
      log("Creating escrow…");
      const tx = await escrow.createEscrow(worker, arbiter, CFG.baseSepolia.mockUsdc, amount, deadline);
      log("createEscrow sent: " + tx.hash + " — " + escrowLink(tx.hash));
      const rc = await tx.wait();
      log("Escrow created in block " + rc.blockNumber + ". Watcher on Lasna will track it.");
      await refreshBalance();
      await loadEscrows();
    } catch (e) {
      log("Create FAILED: " + (e && e.message ? e.message.split("\n")[0] : e));
    } finally {
      btn.disabled = false;
    }
  }

  async function mint() {
    if (!signer || !usdc) return;
    const btn = $("mintBtn");
    btn.disabled = true;
    try {
      const tx = await usdc.mint(account, ethers.parseUnits("1000", 6));
      log("Mint sent: " + tx.hash);
      await tx.wait();
      log("Minted 1,000 mUSDC.");
      await refreshBalance();
    } catch (e) {
      log("Mint FAILED: " + (e && e.message ? e.message.split("\n")[0] : e));
    } finally {
      btn.disabled = false;
    }
  }

  $("connectBtn").addEventListener("click", connect);
  $("createBtn").addEventListener("click", createEscrow);
  $("mintBtn").addEventListener("click", mint);
  $("refreshBtn").addEventListener("click", async () => { await loadEscrows(); await refreshWatcher(); await refreshBalance(); });

  if (!configured()) {
    log("Frontend loaded. Contracts not deployed yet — fill config.js after deployment.");
  } else {
    log("Frontend loaded. Contracts configured.");
  }
  refreshWatcher();
  setInterval(refreshWatcher, 60000);
})();
