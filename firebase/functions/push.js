/** 通知の中身と送り方。サーバーに触らずに確かめられるよう、index.js と分ける */

const message = (title, body, kind, collapseID) => ({
  notification: { title, body },
  data: { kind },
  apns: { headers: { "apns-collapse-id": collapseID }, payload: { aps: { sound: "default" } } },
});

export const boxMessage = (sender, code) =>
  message(`${sender}さんからプレゼントが届きました`, "タップして確かめましょう", "box", `box-${code}`);

export const requestMessage = (sender, uid) =>
  message(`${sender}さんからフレンド申請が届きました`, "タップして確かめましょう", "request", `request-${uid}`);

const GONE = new Set(["messaging/registration-token-not-registered", "messaging/invalid-registration-token"]);

export const deadTokens = (tokens, responses) => tokens.filter((_, index) => GONE.has(responses[index].error?.code));

export async function notify({ tokens, message, send, remove }) {
  if (tokens.length === 0) return { devices: 0, sent: 0, errors: [] };
  const { responses } = await send({ ...message, tokens });
  await Promise.all(deadTokens(tokens, responses).map(remove));
  const errors = responses.filter(({ success }) => !success).map(({ error }) => error?.code);
  return { devices: tokens.length, sent: tokens.length - errors.length, errors };
}
