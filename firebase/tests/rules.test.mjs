import { after, before, beforeEach, test } from "node:test";
import { readFileSync } from "node:fs";
import { assertFails, assertSucceeds, initializeTestEnvironment } from "@firebase/rules-unit-testing";
import { collection, deleteDoc, doc, getDoc, getDocs, setDoc, Timestamp, updateDoc, writeBatch } from "firebase/firestore";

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
