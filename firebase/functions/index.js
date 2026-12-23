import { initializeApp } from "firebase-admin/app";
import { getFirestore } from "firebase-admin/firestore";
import { getMessaging } from "firebase-admin/messaging";
import { logger, setGlobalOptions } from "firebase-functions";
import { onDocumentCreated } from "firebase-functions/v2/firestore";
import { boxMessage, notify, requestMessage } from "./push.js";

initializeApp();
// 台数を絞り、使いすぎで費用が跳ねないようにする
setGlobalOptions({ region: "asia-northeast1", maxInstances: 2, memory: "256MiB" });

async function push(uid, message) {
  const devices = getFirestore().collection(`people/${uid}/devices`);
  const { docs } = await devices.limit(20).get();
  const result = await notify({
    tokens: docs.map((doc) => doc.id),
    message,
    send: (multicast) => getMessaging().sendEachForMulticast(multicast),
    remove: (token) => devices.doc(token).delete(),
  });
  // 届かないときに原因を追えるように。だれに送ったかは残さない
  logger.info("push", { kind: message.data.kind, ...result });
}

/** フレンドから箱が届いた。名前は受け取る側の一覧から引き、外した相手なら知らせない */
export const onGift = onDocumentCreated("people/{uid}/inbox/{code}", async ({ params, data }) => {
  const friend = await getFirestore().doc(`people/${params.uid}/friends/${data.get("from")}`).get();
  if (!friend.exists || friend.get("blocked")) return;
  await push(params.uid, boxMessage(friend.get("name"), params.code));
});

/** 検索から申請が届いた */
export const onFriendRequest = onDocumentCreated("people/{uid}/requests/{from}", async ({ params, data }) => {
  await push(params.uid, requestMessage(data.get("name"), params.from));
});
