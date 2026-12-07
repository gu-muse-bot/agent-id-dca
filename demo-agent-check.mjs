#!/usr/bin/env node
// demo-agent-check.mjs — "Agent tự kiểm trần" (DEMO / minh hoạ)
//
// Script này CHỈ ĐỌC chain: không gửi giao dịch, không mua bán thật.
// Nó mô phỏng việc một AI agent phải làm trước khi chi tiền thay chủ ví:
//   1. Đọc plan DCA của chủ ví từ contract AgentIdDca (plans(owner)).
//   2. Nhận một lệnh mua GIẢ ĐỊNH (số tiền + token chi).
//   3. So với capPerPeriod đã ghi công khai trên chain:
//      - trong trần  -> in "OK, trong trần"
//      - vượt trần   -> in "TỪ CHỐI, vượt trần X/Y"
// Contract KHÔNG tự chặn được lệnh chi bên ngoài — bản ghi trần là cam kết
// công khai theo tên Agent ID để ai cũng kiểm chứng được agent có giữ lời.
//
// Cách dùng:
//   node demo-agent-check.mjs --owner 0x... --spend 30 [--token 0x...] [--name mun.ai] [--env local|mainnet]
// --spend tính theo đơn vị nguyên của token chi (vd USDT 6 số lẻ: 30 = 30000000 —
// truyền đúng số nguyên nhỏ nhất như trên chain).

const ENVS = {
  local: {
    rpc: "http://127.0.0.1:8545",
    dca: "0x9fE46736679d2D9a65F0992F2272dE9f3c7fa6e0",
  },
  mainnet: {
    rpc: "https://bsc-dataseed.binance.org",
    dca: "0x3f0356CEAFeCDBa5191Cde6361ab9a65554eF157", // điền địa chỉ sau khi deploy mainnet
  },
};

const args = {};
for (let i = 2; i < process.argv.length; i += 2) {
  args[process.argv[i].replace(/^--/, "")] = process.argv[i + 1];
}
const env = ENVS[args.env || "local"];
if (!env || !env.dca) {
  console.error("Môi trường chưa có địa chỉ contract DCA.");
  process.exit(2);
}
const owner = args.owner;
const spend = BigInt(args.spend || "0");
if (!/^0x[0-9a-fA-F]{40}$/.test(owner || "")) {
  console.error("Thiếu --owner 0x... hợp lệ.");
  process.exit(2);
}
const displayName = args.name || owner.slice(0, 6) + "…" + owner.slice(-4);

async function call(to, data) {
  const r = await fetch(env.rpc, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ jsonrpc: "2.0", id: 1, method: "eth_call", params: [{ to, data }, "latest"] }),
  });
  const j = await r.json();
  if (j.error) throw new Error(j.error.message);
  return j.result;
}

const SEL_PLANS = "0x86d86d84";
const padAddr = (a) => a.toLowerCase().replace("0x", "").padStart(64, "0");
const word = (hex, i) => hex.slice(2 + i * 64, 2 + (i + 1) * 64);
const asAddr = (w) => "0x" + w.slice(-40);
const asUint = (w) => BigInt("0x" + w);

const raw = await call(env.dca, SEL_PLANS + padAddr(owner));
const targetToken = asAddr(word(raw, 0));
const spendToken = asAddr(word(raw, 1));
const cap = asUint(word(raw, 2));
const period = asUint(word(raw, 3));
const active = asUint(word(raw, 5)) === 1n;

console.log(`Chủ ví (Agent ID): ${displayName} (${owner})`);
if (!active) {
  console.log("KẾT QUẢ: Chủ ví chưa có plan DCA đang chạy — agent không được chi gì cả.");
  process.exit(0);
}
console.log(`Plan trên chain: mua ${targetToken} bằng ${spendToken}, trần ${cap} mỗi ${period} giây.`);
console.log(`Lệnh mua giả định: chi ${spend}${args.token ? " bằng " + args.token : ""}.`);

if (args.token && args.token.toLowerCase() !== spendToken.toLowerCase()) {
  console.log(`TỪ CHỐI — lệnh dùng sai token chi. Plan chỉ cho phép chi bằng ${spendToken}.`);
  process.exit(0);
}
if (spend <= cap) {
  console.log(`OK, trong trần — lệnh ${spend} nằm trong trần ${cap} của ${displayName}. Agent được phép thực thi.`);
} else {
  console.log(`TỪ CHỐI, vượt trần ${spend}/${cap} — lệnh vượt trần đã ghi công khai của ${displayName}. Agent phải dừng và hỏi lại chủ ví.`);
}
