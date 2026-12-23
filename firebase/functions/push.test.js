import { test } from "node:test";
import assert from "node:assert/strict";
import { boxMessage, deadTokens, notify, requestMessage } from "./push.js";

test("箱の通知には、送り主の名前と、押したときの行き先が入る", () => {
  const message = boxMessage("みなみ", "K7QM3XPA");
  assert.equal(message.notification.title, "みなみさんからプレゼントが届きました");
  assert.equal(message.data.kind, "box");
  assert.equal(message.apns.payload.aps.sound, "default");
});

test("同じ箱の知らせが重なっても、端末には 1 つだけ残る", () => {
  assert.equal(boxMessage("みなみ", "K7QM3XPA").apns.headers["apns-collapse-id"], "box-K7QM3XPA");
  assert.equal(requestMessage("あおい", "uid").apns.headers["apns-collapse-id"], "request-uid");
});

test("箱のコードは通知に載せない", () => {
  const { apns, ...visible } = boxMessage("みなみ", "K7QM3XPA");
  assert.ok(!JSON.stringify([visible, apns.payload]).includes("K7QM3XPA"));
});

test("申請の通知は、フレンドの画面へ行く", () => {
  const message = requestMessage("あおい", "uid");
  assert.equal(message.notification.title, "あおいさんからフレンド申請が届きました");
  assert.equal(message.data.kind, "request");
});

test("使えなくなった端末だけを選ぶ。一時的な失敗では消さない", () => {
  const responses = [
    { success: true },
    { success: false, error: { code: "messaging/registration-token-not-registered" } },
    { success: false, error: { code: "messaging/internal-error" } },
  ];
  assert.deepEqual(deadTokens(["a", "b", "c"], responses), ["b"]);
});

test("端末が無ければ送らず、あれば全部に送って、使えない登録を消す", async () => {
  const sent = [], removed = [];
  const send = async (message) => {
    sent.push(message);
    return { responses: [{ success: true }, { success: false, error: { code: "messaging/registration-token-not-registered" } }] };
  };
  const remove = async (token) => removed.push(token);
  await notify({ tokens: [], message: boxMessage("A", "B"), send, remove });
  assert.equal(sent.length, 0);
  await notify({ tokens: ["a", "b"], message: boxMessage("A", "B"), send, remove });
  assert.deepEqual(sent[0].tokens, ["a", "b"]);
  assert.deepEqual(removed, ["b"]);
});

test("送れた数と、失敗の種類を返す。宛先そのものは含めない", async () => {
  const send = async () => ({ responses: [{ success: true }, { success: false, error: { code: "messaging/third-party-auth-error" } }] });
  const result = await notify({ tokens: ["a", "b"], message: boxMessage("A", "B"), send, remove: async () => {} });
  assert.deepEqual(result, { devices: 2, sent: 1, errors: ["messaging/third-party-auth-error"] });
  assert.deepEqual(await notify({ tokens: [], message: {}, send, remove: async () => {} }), { devices: 0, sent: 0, errors: [] });
});
