import {spawn} from "node:child_process";

const hostPath = process.argv[2];
const callerOrigin = process.argv[3];
if (!hostPath || !callerOrigin) {
  console.error("usage: node verify-native-host.mjs <host-path> <caller-origin>");
  process.exit(2);
}

function callHost(message) {
  return new Promise((resolve, reject) => {
    const child = spawn(hostPath, [callerOrigin], {stdio: ["pipe", "pipe", "ignore"]});
    const chunks = [];
    child.stdout.on("data", (chunk) => chunks.push(chunk));
    child.on("error", reject);
    child.on("close", () => {
      const output = Buffer.concat(chunks);
      if (output.length < 4) return reject(new Error("missing response"));
      const length = output.readUInt32LE(0);
      resolve(JSON.parse(output.subarray(4, 4 + length).toString("utf8")));
    });

    const body = Buffer.from(JSON.stringify(message));
    const header = Buffer.alloc(4);
    header.writeUInt32LE(body.length);
    child.stdin.end(Buffer.concat([header, body]));
  });
}

const allowed = await callHost({
  action: "fill",
  site: "proof",
  origin: "http://127.0.0.1:18765"
});
const refused = await callHost({
  action: "fill",
  site: "proof",
  origin: "https://not-approved.example"
});

const fieldsPresent = typeof allowed.username === "string"
  && allowed.username.length > 0
  && typeof allowed.password === "string"
  && allowed.password.length > 0;
const refusedCleanly = refused.ok === false && refused.reason === "not_allowed";

console.log(`native_fill_ok=${allowed.ok === true && fieldsPresent}`);
console.log(`wrong_origin_refused=${refusedCleanly}`);
process.exit(allowed.ok === true && fieldsPresent && refusedCleanly ? 0 : 1);
