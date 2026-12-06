#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { readFile, stat } from "node:fs/promises";
import { createHash } from "node:crypto";
import { deliveryPath, mp4Header, uploadFileAllowed } from "../lib/portal/delivery-media.ts";

const actor = process.env.ANIME_SUPPLIER_EMAIL;
const password = process.env.ANIME_SUPPLIER_PASSWORD;
const key = process.env.ANIME_PUBLISHABLE_KEY;
const [delivery, mode, file, ...extra] = process.argv.slice(2);
const path = deliveryPath(delivery ?? "");
const root = "https://brwxzsvecdlmnyxpvxdn.supabase.co";

async function run() {
  if (!path || !["check", "upload", "attach-existing"].includes(mode)
      || (mode === "upload") !== Boolean(file) || extra.length) {
    throw new Error("Usage: node scripts/import-episode.mjs <delivery UUID> check|upload <file.mp4>|attach-existing");
  }
  if (!actor || !password || !key) throw new Error("Set ANIME_SUPPLIER_EMAIL, ANIME_SUPPLIER_PASSWORD and ANIME_PUBLISHABLE_KEY.");
  if (!key.startsWith("sb_publishable_")) throw new Error("A publishable key is required.");

  let token;
  async function request(endpoint, options, label) {
    const result = await fetch(root + endpoint, {
      ...options,
      headers: { apikey: key, ...(token ? { Authorization: "Bearer " + token } : {}), ...options.headers },
      redirect: "error",
      signal: AbortSignal.timeout(120_000),
    });
    if (!result.ok) throw new Error(label + " failed (HTTP " + result.status + ").");
    return result.json();
  }
  const json = (endpoint, payload, label) => request(endpoint, {
    method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(payload),
  }, label);

  const session = await json("/auth/v1/token?grant_type=password", {email:actor,password}, "Supplier sign-in");
  token = session.access_token;
  if (typeof token !== "string" || !token) throw new Error("Supplier sign-in did not return a session.");
  const status = () => json("/rest/v1/rpc/anime_delivery_media_status", {p_delivery:delivery}, "Read delivery");
  const before = await status();
  if (!before || before.path !== path) throw new Error("The delivery has no accessible private upload reservation.");
  if (mode === "check") {
    console.log(JSON.stringify({delivery,state:before.state,canUpload:before.can_upload,canAttach:before.can_attach,bytes:before.bytes}));
    return;
  }
  if (mode === "upload") {
    if (before.can_upload !== true) throw new Error("The owning supplier cannot upload to this delivery in its current state.");
    const info = await stat(file);
    if (!info.isFile() || !uploadFileAllowed(file, info.size, "video/mp4")) throw new Error("Expected an MP4 file of up to 50 MiB.");
    const bytes = await readFile(file);
    if (!mp4Header(bytes) || bytes.length !== info.size) throw new Error("Invalid or changed MP4.");
    const probe = spawnSync("ffprobe", ["-v","error","-f","mov","-show_entries","format=duration:stream=codec_type,codec_name",
      "-of","json","-i","pipe:0"], { input:bytes,encoding:"utf8",timeout:30_000 });
    if (probe.status !== 0) throw new Error("FFprobe could not validate the MP4. Install FFmpeg and check the file.");
    const media = JSON.parse(probe.stdout);
    const duration = Number(media.format?.duration);
    if (!media.streams?.some(stream => stream.codec_type === "video" && stream.codec_name === "h264")
      || !Number.isFinite(duration) || duration <= 0 || duration > 86400) {
      throw new Error("Expected a playable H.264 video with a valid duration.");
    }
    const sha = createHash("sha256").update(bytes).digest("hex");
    await request("/storage/v1/object/anime-licensed-media/"+path, {
      method:"POST",headers:{"Content-Type":"video/mp4","x-upsert":"false"},body:bytes,
    }, "Upload");
    console.log(JSON.stringify({delivery,sha256:sha,durationSeconds:duration}));
  } else if (!before.can_attach) {
    if (before.state === "attached") { console.log("The reservation already has attached media."); return; }
    throw new Error("No uploaded object is ready for attachment by this supplier.");
  }
  const attached = await json("/rest/v1/rpc/anime_attach_delivery_media", {p_delivery:delivery}, "Attach media");
  const after = await status();
  if (attached !== true || after?.state !== "attached" || after.path !== path) throw new Error("Attachment could not be verified.");
  console.log(JSON.stringify({delivery,state:after.state,bytes:after.bytes,objectVersion:after.object_version}));
}
try { await run(); }
catch (error) { console.error(error instanceof Error ? error.message : "Import failed."); process.exitCode = 1; }
