import { after, before, beforeEach, test } from "node:test";
import { readFileSync } from "node:fs";
import { assertFails, assertSucceeds, initializeTestEnvironment } from "@firebase/rules-unit-testing";
import { serverTimestamp, Bytes, collection, deleteDoc, doc, getDoc, getDocs, limit, query, setDoc, Timestamp, updateDoc, where, writeBatch } from "firebase/firestore";

const HOUR = 3600 * 1000;
let env, sender, receiver, stranger;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: "demo-okuribako",
    firestore: { rules: readFileSync(new URL("../firestore.rules", import.meta.url), "utf8") },
  });
});
after(() => env.cleanup());
beforeEach(async () => {
  await env.clearFirestore();
  sender = env.authenticatedContext("sender").firestore();
  receiver = env.authenticatedContext("receiver").firestore();
  stranger = env.unauthenticatedContext().firestore();
});

const box = (openAt, extra = {}) => ({
  title: "箱", color: "red", openAt: Timestamp.fromMillis(openAt), ownerUid: "sender",
  createdAt: Timestamp.now(), schemaVersion: 1, ...extra,
});
const content = (extra = {}) => ({ message: "本文", ownerUid: "sender", ...extra });
const boxRef = (db, code = "K7QM3XPA") => doc(db, "boxes", code);
const contentRef = (db, code = "K7QM3XPA") => doc(db, "boxes", code, "content", "main");

function send(db, openAt, boxExtra, contentExtra) {
  const batch = writeBatch(db);
  batch.set(boxRef(db), box(openAt, boxExtra));
  batch.set(contentRef(db), content(contentExtra));
  return batch.commit();
}

test("箱と中身をまとめて送れる", async () => {
  await assertSucceeds(send(sender, Date.now() + HOUR));
});

test("開ける日の前は、相手は箱の情報だけ見られて中身は見られない", async () => {
  await send(sender, Date.now() + HOUR);
  await assertSucceeds(getDoc(boxRef(receiver)));
  await assertFails(getDoc(contentRef(receiver)));
});

test("開ける日を過ぎたら、相手も中身を見られる", async () => {
  await send(sender, Date.now() - 1000);
  await assertSucceeds(getDoc(contentRef(receiver)));
});

test("送り主は開ける日の前でも中身を見られる", async () => {
  await send(sender, Date.now() + HOUR);
  await assertSucceeds(getDoc(contentRef(sender)));
});

test("ログインしていなければ何も見られない", async () => {
  await send(sender, Date.now() - 1000);
  await assertFails(getDoc(boxRef(stranger)));
  await assertFails(getDoc(contentRef(stranger)));
});

const memoryRef = (db, index) => doc(db, "boxes", "K7QM3XPA", "content", `memory${index}`);
function sendWithMemories(db, openAt, count = 6) {
  const batch = writeBatch(db);
  batch.set(boxRef(db), box(openAt));
  batch.set(contentRef(db), content({ memoryCount: count }));
  for (let i = 0; i < count; i++) batch.set(memoryRef(db, i), { photoBase64: "x", ownerUid: "sender" });
  return batch.commit();
}

test("思い出の写真も、開ける日まで見られない", async () => {
  await assertSucceeds(sendWithMemories(sender, Date.now() + HOUR));
  for (let i = 0; i < 6; i++) await assertFails(getDoc(memoryRef(receiver, i)));
  await assertSucceeds(getDoc(memoryRef(sender, 0)));
});

test("開ける日を過ぎたら、思い出の写真も見られる", async () => {
  await sendWithMemories(sender, Date.now() - 1000);
  for (let i = 0; i < 6; i++) await assertSucceeds(getDoc(memoryRef(receiver, i)));
  await assertFails(getDoc(memoryRef(stranger, 0)));
});

test("思い出の写真は 6 枚まで、送り主だけが書ける", async () => {
  await send(sender, Date.now() + HOUR);
  await assertFails(setDoc(memoryRef(sender, 6), { photoBase64: "x", ownerUid: "sender" }));
  await assertFails(setDoc(memoryRef(receiver, 0), { photoBase64: "x", ownerUid: "receiver" }));
});

test("何枚入っているか知らなくても、まとめて消せる", async () => {
  await sendWithMemories(sender, Date.now() + HOUR, 2);
  const everything = (db) => {
    const batch = writeBatch(db);
    for (let i = 0; i < 6; i++) batch.delete(memoryRef(db, i));
    batch.delete(contentRef(db));
    batch.delete(boxRef(db));
    return batch.commit();
  };
  await assertFails(everything(receiver));
  await assertSucceeds(everything(sender));
  await env.withSecurityRulesDisabled(async (context) => {
    const left = await getDocs(collection(context.firestore(), "boxes", "K7QM3XPA", "content"));
    if (left.size !== 0) throw new Error(`${left.size} 件残っている`);
  });
});

test("箱や中身を一覧できない", async () => {
  await send(sender, Date.now() - 1000);
  await assertFails(getDocs(collection(receiver, "boxes")));
  await assertFails(getDocs(collection(receiver, "boxes", "K7QM3XPA", "content")));
});

test("他人の名前では送れない", async () => {
  await assertFails(setDoc(boxRef(receiver), box(Date.now())));
});

test("開ける日が日時でない箱は作れない", async () => {
  await assertFails(setDoc(boxRef(sender), { ...box(Date.now()), openAt: "2026-12-25" }));
});

test("他人の箱に中身を書き込めない", async () => {
  await setDoc(boxRef(sender), box(Date.now() + HOUR));
  await assertFails(setDoc(contentRef(receiver), content({ ownerUid: "receiver" })));
  await assertFails(setDoc(contentRef(receiver), content()));
});

test("箱が無いところに中身だけを書けない", async () => {
  await assertFails(setDoc(contentRef(sender), content()));
});

test("main 以外の中身は作れない", async () => {
  await setDoc(boxRef(sender), box(Date.now() + HOUR));
  await assertFails(setDoc(doc(sender, "boxes", "K7QM3XPA", "content", "extra"), content()));
});

test("送った後は、送り主でも書き換えられない", async () => {
  await send(sender, Date.now() + HOUR);
  await assertFails(updateDoc(boxRef(sender), { openAt: Timestamp.fromMillis(0) }));
  await assertFails(updateDoc(contentRef(sender), { message: "変更" }));
});

test("同じコードの箱を上書きできない", async () => {
  await send(sender, Date.now() + HOUR);
  await assertFails(setDoc(boxRef(receiver), box(0, { ownerUid: "receiver" })));
});

test("消せるのは送り主だけで、箱と中身をまとめて消せる", async () => {
  await send(sender, Date.now() - 1000);
  await assertFails(deleteDoc(boxRef(receiver)));
  await assertFails(deleteDoc(contentRef(receiver)));
  const batch = writeBatch(sender);
  batch.delete(contentRef(sender));
  batch.delete(boxRef(sender));
  await assertSucceeds(batch.commit());
});

// MARK: フレンド。receiver がコードを渡し、sender が追加する

const CODE = "FR2ENDAA", BOX = "K7QM3XPA";
const codeRef = (db, code = CODE) => doc(db, "friendCodes", code);
const friendRef = (db, uid, friend) => doc(db, "people", uid, "friends", friend);
const inboxRef = (db, uid, code = BOX) => doc(db, "people", uid, "inbox", code);
const entry = (name, extra = {}) => ({ name, via: CODE, blocked: false, ...extra });
const publish = () => setDoc(codeRef(receiver), { ownerUid: "receiver", name: "うけとり" });

function befriend(extra) {
  const batch = writeBatch(sender);
  batch.set(friendRef(sender, "sender", "receiver"), entry("うけとり"));
  batch.set(friendRef(sender, "receiver", "sender"), entry("おくり", extra));
  return batch.commit();
}

test("フレンドコードは、知っている人だけが引ける。一覧と横取りはできない", async () => {
  await assertSucceeds(publish());
  await assertSucceeds(getDoc(codeRef(sender)));
  await assertFails(getDoc(codeRef(stranger)));
  await assertFails(getDocs(collection(sender, "friendCodes")));
  await assertFails(setDoc(codeRef(sender), { ownerUid: "sender", name: "横取り" }));
  await assertFails(deleteDoc(codeRef(sender)));
  await assertSucceeds(updateDoc(codeRef(receiver), { name: "新しい名前" }));
});

test("フレンドコードに、長すぎる名前や余計な項目は入れられない", async () => {
  await assertFails(setDoc(codeRef(receiver), { ownerUid: "receiver", name: "" }));
  await assertFails(setDoc(codeRef(receiver), { ownerUid: "receiver", name: "あ".repeat(21) }));
  await assertFails(setDoc(codeRef(receiver), { ownerUid: "receiver", name: "名前", mail: "x" }));
  await assertFails(setDoc(codeRef(receiver, "short"), { ownerUid: "receiver", name: "名前" }));
});

test("コードを知っていれば、1 回でお互いがフレンドになる", async () => {
  await publish();
  await assertSucceeds(befriend());
  await assertSucceeds(getDocs(collection(receiver, "people", "receiver", "friends")));
  // もう一度追加しても失敗しない
  await assertSucceeds(befriend());
});

test("相手のコードを知らなければ、相手のフレンドになれない", async () => {
  await publish();
  await assertFails(befriend({ via: "ZZZZZZZZ" }));
  await setDoc(codeRef(sender, "SENDERAA"), { ownerUid: "sender", name: "おくり" });
  await assertFails(befriend({ via: "SENDERAA" }));
  // 他の人になりすまして追加することもできない
  await assertFails(setDoc(friendRef(sender, "receiver", "someone"), entry("だれか")));
});

test("フレンド一覧と届き物は、本人しか見られない", async () => {
  await publish();
  await befriend();
  await assertFails(getDocs(collection(sender, "people", "receiver", "friends")));
  await assertFails(getDoc(friendRef(sender, "receiver", "sender")));
  await assertFails(getDocs(collection(sender, "people", "receiver", "inbox")));
});

test("フレンドには、自分の箱だけを届けられる", async () => {
  await publish();
  await send(sender, Date.now() + HOUR);
  await assertFails(setDoc(inboxRef(sender, "receiver"), { from: "sender" }));
  await befriend();
  await assertSucceeds(setDoc(inboxRef(sender, "receiver"), { from: "sender" }));
  await assertSucceeds(setDoc(inboxRef(sender, "receiver"), { from: "sender" }));
  await assertFails(setDoc(inboxRef(sender, "receiver"), { from: "someone" }));
  await assertFails(setDoc(inboxRef(sender, "receiver"), { from: "sender", note: "x" }));
  await assertFails(setDoc(inboxRef(sender, "receiver", "NOBOXAAA"), { from: "sender" }));
  // 受け取った箱を、自分のもののように転送できない
  await assertFails(setDoc(inboxRef(receiver, "sender"), { from: "receiver" }));
  await assertSucceeds(getDocs(collection(receiver, "people", "receiver", "inbox")));
  await assertSucceeds(deleteDoc(inboxRef(receiver, "receiver")));
});

test("外された人は、届けることも、追加し直すことも、外されたことを消すこともできない", async () => {
  await publish();
  await send(sender, Date.now() + HOUR);
  await befriend();
  await assertSucceeds(updateDoc(friendRef(receiver, "receiver", "sender"), { blocked: true }));
  await assertFails(setDoc(inboxRef(sender, "receiver"), { from: "sender" }));
  await assertFails(befriend());
  await assertFails(deleteDoc(friendRef(sender, "receiver", "sender")));
  // 外した本人は戻せる
  await assertSucceeds(setDoc(friendRef(receiver, "receiver", "sender"), entry("おくり")));
  await assertSucceeds(setDoc(inboxRef(sender, "receiver"), { from: "sender" }));
});

test("名前を変えたら、フレンドの一覧でも自分の名前だけを直せる。やめるときは消せる", async () => {
  await publish();
  await befriend();
  await assertSucceeds(updateDoc(friendRef(receiver, "sender", "receiver"), { name: "新しい名前" }));
  await assertFails(updateDoc(friendRef(receiver, "sender", "receiver"), { blocked: true }));
  await assertSucceeds(deleteDoc(friendRef(receiver, "sender", "receiver")));
  await assertSucceeds(deleteDoc(friendRef(receiver, "receiver", "sender")));
  await assertSucceeds(deleteDoc(codeRef(receiver)));
});

// MARK: アカウント・ユーザー ID・検索・申請

const HANDLE = "minami_1225";
const login = (uid, provider = "google.com") => env.authenticatedContext(uid, { firebase: { sign_in_provider: provider } }).firestore();
const personRef = (db, uid) => doc(db, "people", uid);
const handleRef = (db, handle = HANDLE) => doc(db, "handles", handle);
const directoryRef = (db, handle = HANDLE) => doc(db, "directory", handle);
const requestRef = (db, uid, from) => doc(db, "people", uid, "requests", from);
const sentRef = (db, uid, to) => doc(db, "people", uid, "sent", to);
const owned = (uid, name = "みなみ", extra = {}) => ({ ownerUid: uid, name, ...extra });

test("自分の設定は、本人だけが見られて書ける", async () => {
  await assertSucceeds(setDoc(personRef(receiver, "receiver"), { name: "みなみ", code: CODE, handle: HANDLE }));
  await assertSucceeds(getDoc(personRef(receiver, "receiver")));
  await assertFails(getDoc(personRef(sender, "receiver")));
  await assertFails(setDoc(personRef(sender, "receiver"), { name: "x", code: CODE }));
  await assertFails(setDoc(personRef(receiver, "receiver"), { name: "みなみ", code: CODE, mail: "x" }));
  await assertSucceeds(deleteDoc(personRef(receiver, "receiver")));
});

test("ユーザー ID は早い者勝ちで、ログインした人だけが取れる", async () => {
  const me = login("receiver"), other = login("sender", "apple.com"), guest = login("guest", "anonymous");
  await assertFails(setDoc(handleRef(guest), owned("guest")));
  await assertSucceeds(setDoc(handleRef(me), owned("receiver")));
  await assertFails(setDoc(handleRef(other), owned("sender")));
  await assertFails(deleteDoc(handleRef(other)));
  await assertSucceeds(getDoc(handleRef(guest)));
  await assertFails(getDocs(collection(other, "handles")));
  for (const good of ["mina.mi_12", "a.b.c", "a".repeat(15)]) await assertSucceeds(setDoc(handleRef(me, good), owned("receiver")));
  for (const bad of ["abc", "Minami", "1minami", "mi-nami", "a".repeat(16), "minami.", "mina..mi", "a.b", ".minami"]) await assertFails(setDoc(handleRef(me, bad), owned("receiver")));
  await assertSucceeds(updateDoc(handleRef(me), { name: "みなちゃん" }));
  await assertSucceeds(deleteDoc(handleRef(me)));
});

test("検索に出せるのは自分の ID だけ。検索はログインした人が 10 件まで", async () => {
  const me = login("receiver"), other = login("sender"), guest = login("guest", "anonymous");
  const entry = owned("receiver", "みなみ", { grams: ["min", "ina"] });
  await assertFails(setDoc(directoryRef(me), entry));
  await setDoc(handleRef(me), owned("receiver"));
  await assertSucceeds(setDoc(directoryRef(me), entry));
  await assertFails(setDoc(directoryRef(other), { ...entry, ownerUid: "sender" }));
  await assertFails(setDoc(directoryRef(me), { ...entry, grams: Array(121).fill("min") }));
  const search = (db, count) => getDocs(query(collection(db, "directory"), where("grams", "array-contains", "min"), limit(count)));
  await assertSucceeds(search(other, 10));
  await assertFails(search(other, 11));
  await assertFails(search(guest, 10));
  await assertFails(getDocs(collection(other, "directory")));
  await assertSucceeds(deleteDoc(directoryRef(me)));
});

const ask = (from, to, name = "おくり") => {
  const db = login(from), batch = writeBatch(db);
  batch.set(requestRef(db, to, from), { name });
  batch.set(sentRef(db, from, to), { name: "相手" });
  return batch.commit();
};
const approve = (uid, from) => {
  const db = login(uid), batch = writeBatch(db);
  batch.set(friendRef(db, uid, from), { name: "おくり", via: "approval", blocked: false });
  batch.set(friendRef(db, from, uid), { name: "みなみ", via: "approval", blocked: false });
  batch.delete(requestRef(db, uid, from));
  return batch.commit();
};

test("申請を承認すると、お互いがフレンドになる", async () => {
  await assertSucceeds(ask("sender", "receiver"));
  await assertSucceeds(getDocs(collection(login("receiver"), "people", "receiver", "requests")));
  await assertFails(getDocs(collection(login("someone"), "people", "receiver", "requests")));
  // 承認されるまでは届けられない
  await send(sender, Date.now() + HOUR);
  await assertFails(setDoc(inboxRef(sender, "receiver"), { from: "sender" }));
  await assertSucceeds(approve("receiver", "sender"));
  await assertSucceeds(setDoc(inboxRef(sender, "receiver"), { from: "sender" }));
  // もうフレンドなので、申請はできない
  await assertFails(ask("sender", "receiver"));
});

test("申請されていないのに、承認したことにはできない", async () => {
  await assertFails(approve("receiver", "sender"));
  // 自分が申請しただけで、自分で承認することもできない
  await ask("sender", "receiver");
  await assertFails(approve("sender", "receiver"));
  // 他の人の名前で申請できない
  await assertFails(setDoc(requestRef(login("sender"), "receiver", "someone"), { name: "だれか" }));
  await assertFails(ask("guest", "guest"));
});

test("匿名のままでは申請できず、外された人も申請できない。取り消しと却下はできる", async () => {
  await assertFails(setDoc(requestRef(login("guest", "anonymous"), "receiver", "guest"), { name: "だれか" }));
  await ask("sender", "receiver");
  await assertSucceeds(deleteDoc(requestRef(login("sender"), "receiver", "sender")));
  await ask("sender", "receiver");
  await assertSucceeds(deleteDoc(requestRef(login("receiver"), "receiver", "sender")));
  await ask("sender", "receiver");
  await approve("receiver", "sender");
  await updateDoc(friendRef(login("receiver"), "receiver", "sender"), { blocked: true });
  await assertFails(ask("sender", "receiver"));
});

test("匿名から始めてログインした人も、ログイン済みとして扱う。無い ID を消しても失敗しない", async () => {
  const linked = env.authenticatedContext("receiver", { firebase: { sign_in_provider: "anonymous", identities: { "google.com": ["1"] } } }).firestore();
  const guest = env.authenticatedContext("guest", { firebase: { sign_in_provider: "anonymous", identities: {} } }).firestore();
  await assertSucceeds(deleteDoc(handleRef(linked)));
  await assertSucceeds(deleteDoc(directoryRef(linked)));
  await assertSucceeds(setDoc(handleRef(linked), owned("receiver")));
  await assertFails(setDoc(handleRef(guest, "guest_1"), owned("guest")));
});

test("匿名のままではフレンドの登録も追加もできない。前に登録した分は、読めて消せる", async () => {
  const guest = login("sender", "anonymous"), person = { name: "おくり", code: "K7QM3XPA" };
  const mine = { ownerUid: "sender", name: "おくり" };
  await publish();
  await assertFails(setDoc(codeRef(guest, "K7QM3XPA"), mine));
  await assertFails(setDoc(personRef(guest, "sender"), person));
  await assertFails(setDoc(friendRef(guest, "sender", "receiver"), entry("うけとり")));
  await assertFails(setDoc(friendRef(guest, "receiver", "sender"), entry("おくり")));
  // 前の版で、ログインせずに登録した人
  await setDoc(codeRef(sender, "K7QM3XPA"), mine);
  await setDoc(personRef(sender, "sender"), person);
  await befriend();
  await assertSucceeds(getDoc(personRef(guest, "sender")));
  await assertSucceeds(getDocs(collection(guest, "people", "sender", "friends")));
  await assertSucceeds(getDocs(collection(guest, "people", "sender", "inbox")));
  for (const ref of [friendRef(guest, "receiver", "sender"), friendRef(guest, "sender", "receiver"), personRef(guest, "sender"), codeRef(guest, "K7QM3XPA")]) {
    await assertSucceeds(deleteDoc(ref));
  }
});

test("プロフィールの写真とひとことは、本人だけが書けて、一覧では集められない", async () => {
  const profile = (db, uid) => doc(db, "profiles", uid);
  const icon = Bytes.fromUint8Array(new Uint8Array(1000));
  await assertSucceeds(setDoc(profile(login("sender"), "sender"), { bio: "よろしくね", icon }));
  await assertSucceeds(setDoc(profile(login("sender"), "sender"), {}));
  await assertSucceeds(getDoc(profile(receiver, "sender")));
  await assertFails(getDoc(profile(stranger, "sender")));
  await assertFails(getDocs(query(collection(receiver, "profiles"), limit(1))));
  await assertFails(setDoc(profile(receiver, "sender"), { bio: "いたずら" }));
  await assertFails(deleteDoc(profile(receiver, "sender")));
  await assertFails(setDoc(profile(login("sender"), "sender"), { bio: "あ".repeat(61) }));
  await assertFails(setDoc(profile(login("sender"), "sender"), { icon: "文字" }));
  await assertFails(setDoc(profile(login("sender"), "sender"), { icon: Bytes.fromUint8Array(new Uint8Array(60_001)) }));
  await assertFails(setDoc(profile(login("sender"), "sender"), { mail: "a@example.com" }));
  await assertSucceeds(deleteDoc(profile(login("sender"), "sender")));
});

test("通知の宛先は、本人だけが読み書きできる", async () => {
  const device = (db, uid) => doc(db, "people", uid, "devices", "token");
  await assertSucceeds(setDoc(device(login("sender"), "sender"), { updatedAt: serverTimestamp() }));
  await assertSucceeds(getDocs(collection(login("sender"), "people", "sender", "devices")));
  await assertFails(getDoc(device(receiver, "sender")));
  await assertFails(getDocs(collection(receiver, "people", "sender", "devices")));
  // 他人の通知を、自分の端末に向けさせない
  await assertFails(setDoc(device(receiver, "sender"), { updatedAt: serverTimestamp() }));
  await assertFails(deleteDoc(device(receiver, "sender")));
  await assertFails(setDoc(device(login("sender"), "sender"), { updatedAt: serverTimestamp(), name: "余計な情報" }));
  await assertSucceeds(deleteDoc(device(login("sender"), "sender")));
});

test("自分が送った箱だけは一覧できる。アカウントを消すときに、まとめて消すため", async () => {
  await send(sender, Date.now() + HOUR);
  const mine = (db, uid) => getDocs(query(collection(db, "boxes"), where("ownerUid", "==", uid)));
  const found = await assertSucceeds(mine(sender, "sender"));
  if (found.size !== 1) throw new Error(`${found.size} 件`);
  await assertFails(mine(receiver, "sender"));
  await assertFails(mine(stranger, "sender"));
});

test("人と箱を通報できる。通報は、だれも読めず、消せない", async () => {
  const report = (db, target, extra = {}) => setDoc(doc(db, "reports", `receiver_${target}`), {
    reporterUid: "receiver", kind: "person", target, reason: "harassment", createdAt: serverTimestamp(), ...extra,
  });
  await assertSucceeds(report(receiver, "sender"));
  // もう一度通報しても、失敗しない
  await assertSucceeds(report(receiver, "sender", { reason: "inappropriate" }));
  // 箱は、ログインしていない人にも届く
  await assertSucceeds(report(login("receiver", "anonymous"), BOX, { kind: "box" }));
  // 箱を消して逃げられても分かるように、送り主も残す
  await assertSucceeds(report(receiver, BOX, { kind: "box", owner: "sender" }));
  await assertFails(report(receiver, BOX, { kind: "box", owner: 1 }));
  await assertFails(getDoc(doc(receiver, "reports", "receiver_sender")));
  await assertFails(getDocs(collection(receiver, "reports")));
  await assertFails(deleteDoc(doc(receiver, "reports", "receiver_sender")));
  // 他の人になりすまさない
  await assertFails(report(sender, "someone"));
  await assertFails(setDoc(doc(sender, "reports", "receiver_x"), { reporterUid: "sender", kind: "person", target: "x", reason: "other", createdAt: serverTimestamp() }));
  await assertFails(report(stranger, "sender"));
  await assertFails(report(receiver, "sender", { kind: "その他" }));
  await assertFails(report(receiver, "sender", { reason: "あ".repeat(31) }));
  await assertFails(report(receiver, "a".repeat(129)));
  await assertFails(report(receiver, "sender", { createdAt: Timestamp.fromMillis(0) }));
  await assertFails(report(receiver, "sender", { memo: "余計な情報" }));
});

test("申請してきた人をブロックすると、もう申請できない", async () => {
  await ask("sender", "receiver");
  const db = login("receiver"), batch = writeBatch(db);
  batch.set(friendRef(db, "receiver", "sender"), { name: "おくり", via: "blocking", blocked: true });
  batch.delete(requestRef(db, "receiver", "sender"));
  await assertSucceeds(batch.commit());
  await assertFails(ask("sender", "receiver"));
});
