// Agent ID DCA — vanilla JS, no dependencies.
// Read path: plain JSON-RPC eth_call to the configured RPC.
// Write path: window.ethereum (MetaMask / Binance Wallet) when available.

const ENVS = {
  // Local demo against anvil (forge create addresses from the 02/12 run).
  local: {
    name: "Local anvil (demo)",
    rpc: "http://127.0.0.1:8545",
    chainId: 31337,
    registry: "0x5FbDB2315678afecb367f032d93F642f64180aa3",
    dca: "0x9fE46736679d2D9a65F0992F2272dE9f3c7fa6e0",
  },
  // Mainnet: registry is the official SPACE ID Agent ID contract from
  // Binance's hackathon announcement. `dca` is filled in after deploy.
  mainnet: {
    name: "BNB Chain mainnet",
    rpc: "https://bsc-dataseed.binance.org",
    chainId: 56,
    registry: "0x60B9262456dE011F7d15a54CdD8c48bAaa8B022F",
    dca: "0x3f0356CEAFeCDBa5191Cde6361ab9a65554eF157",
  },
};

// Pick env by ?env=local for the anvil demo, default mainnet.
const qs = new URLSearchParams(location.search);
const ENV = ENVS[qs.get("env")] || ENVS.mainnet;

const SEL = {
  balanceOf: "0x70a08231",
  hasAgentId: "0x4eab3ef2",
  participantCount: "0x362f04c0",
  participants: "0x35c1d349",
  streak: "0x6a2a6518",
  totalCheckIns: "0x828e1ffd",
  plans: "0x86d86d84",
  registerPlan: "0xc4220b78", // registerPlan(address targetToken, address spendToken, uint256 capPerPeriod, uint256 periodSeconds)
  cancelPlan: "0xf75b4ddd",
  checkIn: "0x183ff085",
};

const $ = (id) => document.getElementById(id);
const log = (m) => { $("log").textContent += m + "\n"; };
const padAddr = (a) => a.toLowerCase().replace("0x", "").padStart(64, "0");
const padUint = (n) => BigInt(n).toString(16).padStart(64, "0");
const toUint = (hex) => BigInt(hex || "0x0");
const short = (a) => a.slice(0, 6) + "…" + a.slice(-4);

let account = null;

async function rpc(method, params) {
  const r = await fetch(ENV.rpc, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ jsonrpc: "2.0", id: 1, method, params }),
  });
  const j = await r.json();
  if (j.error) throw new Error(j.error.message || "RPC error");
  return j.result;
}
const call = (to, data) => rpc("eth_call", [{ to, data }, "latest"]);

async function readState() {
  if (!ENV.dca) { $("pNote").textContent = "Contract chưa deploy trên môi trường này."; return; }
  const count = Number(toUint(await call(ENV.dca, SEL.participantCount)));
  $("pCount").textContent = count;
  $("pBar").style.width = Math.min(100, (count / 30) * 100) + "%";
  $("pNote").textContent = count >= 30 ? "Đã đủ 30 địa chỉ — đạt điều kiện Innovation." : `Còn thiếu ${30 - count} địa chỉ nữa.`;
  const rows = [];
  for (let i = 0; i < count; i++) {
    const raw = await call(ENV.dca, SEL.participants + padUint(i));
    const addr = "0x" + raw.slice(-40);
    const [s, t, p] = await Promise.all([
      call(ENV.dca, SEL.streak + padAddr(addr)),
      call(ENV.dca, SEL.totalCheckIns + padAddr(addr)),
      call(ENV.dca, SEL.plans + padAddr(addr)),
    ]);
    const active = toUint("0x" + p.slice(-64)) === 1n;
    rows.push(`<tr><td class="mono">${short(addr)}</td><td>${toUint(s)}</td><td>${toUint(t)}</td><td>${active ? "Có" : "—"}</td></tr>`);
  }
  $("board").innerHTML = rows.length ? rows.join("") : '<tr><td colspan="4" class="mut">Chưa có ai tham gia.</td></tr>';
}

async function checkAddress(addr) {
  if (!/^0x[0-9a-fA-F]{40}$/.test(addr)) { log("Địa chỉ không hợp lệ: " + addr); return; }
  const bal = toUint(await call(ENV.registry, SEL.balanceOf + padAddr(addr)));
  const badge = $("agentIdBadge");
  if (bal > 0n) {
    badge.textContent = "CÓ Agent ID"; badge.className = "badge ok";
    log(`${short(addr)} có Agent ID (balanceOf = ${bal}).`);
  } else {
    badge.textContent = "CHƯA có Agent ID"; badge.className = "badge no";
    log(`${short(addr)} chưa có Agent ID — claim trong Binance App: Wallet → banner Agent ID.`);
  }
  if (ENV.dca) {
    const p = await call(ENV.dca, SEL.plans + padAddr(addr));
    const active = toUint("0x" + p.slice(-64)) === 1n;
    $("planInfo").textContent = active ? "· Địa chỉ này đang có plan DCA chạy." : "· Chưa có plan nào.";
  }
  const canWrite = !!account && account.toLowerCase() === addr.toLowerCase() && bal > 0n;
  $("btnRegister").disabled = !canWrite;
  $("btnCheckIn").disabled = !canWrite;
  $("btnCancel").disabled = !canWrite;
}

async function sendTx(data) {
  if (!window.ethereum) { log("Không thấy ví trình duyệt — chỉ đọc được, không gửi giao dịch được."); return; }
  const txHash = await window.ethereum.request({
    method: "eth_sendTransaction",
    params: [{ from: account, to: ENV.dca, data }],
  });
  log("Đã gửi giao dịch: " + txHash);
  for (let i = 0; i < 30; i++) {
    const rc = await rpc("eth_getTransactionReceipt", [txHash]);
    if (rc) { log(rc.status === "0x1" ? "Giao dịch thành công." : "Giao dịch THẤT BẠI (revert)."); break; }
    await new Promise((r) => setTimeout(r, 1000));
  }
  await readState();
  if (account) await checkAddress(account);
}

function updateCapHint() {
  const v = $("fCap").value;
  try { $("capHint").textContent = "≈ " + (Number(BigInt(v)) / 1e18) + " token chi (nếu token chi có 18 số thập phân)"; }
  catch { $("capHint").textContent = ""; }
}
$("fCap").addEventListener("input", updateCapHint);
updateCapHint();

$("btnConnect").onclick = async () => {
  if (!window.ethereum) { log("Không thấy ví trình duyệt (MetaMask / Binance Wallet). Hãy dán địa chỉ để kiểm tra dạng chỉ-đọc."); return; }
  const accs = await window.ethereum.request({ method: "eth_requestAccounts" });
  account = accs[0];
  // Binance App / MetaMask may sit on another chain — ask the wallet to
  // switch to this environment's chain before any transaction is built.
  try {
    await window.ethereum.request({
      method: "wallet_switchEthereumChain",
      params: [{ chainId: "0x" + ENV.chainId.toString(16) }],
    });
  } catch (e) { log("Ví chưa chuyển mạng: " + (e.message || e)); }
  $("addr").value = account;
  log("Đã nối ví: " + account);
  await checkAddress(account);
};
$("btnCheck").onclick = () => checkAddress($("addr").value.trim());
$("btnRegister").onclick = () => {
  const token = $("fToken").value.trim();
  const spend = $("fSpend").value.trim();
  const cap = $("fCap").value;
  const period = $("fPeriod").value;
  if (!/^0x[0-9a-fA-F]{40}$/.test(token)) { log("Địa chỉ token muốn mua không hợp lệ."); return; }
  if (!/^0x[0-9a-fA-F]{40}$/.test(spend)) { log("Địa chỉ token chi không hợp lệ."); return; }
  sendTx(SEL.registerPlan + padAddr(token) + padAddr(spend) + padUint(cap) + padUint(period));
};
$("btnCheckIn").onclick = () => sendTx(SEL.checkIn);
$("btnCancel").onclick = () => sendTx(SEL.cancelPlan);

$("envName").textContent = ENV.name;
$("dcaAddr").textContent = ENV.dca || "(chưa deploy)";
$("regAddr").textContent = ENV.registry;
readState().catch((e) => { $("pNote").textContent = "Không đọc được contract: " + e.message; log("Lỗi đọc: " + e.message); });
