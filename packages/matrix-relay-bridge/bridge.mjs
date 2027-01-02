#!/usr/bin/env node
import crypto from "node:crypto";
import fs from "node:fs";
import http from "node:http";
import path from "node:path";

const args = process.argv.slice(2);
const configIndex = args.indexOf("--config");
if (configIndex < 0 || !args[configIndex + 1]) {
  console.error("usage: matrix-relay-bridge --config <config.json>");
  process.exit(2);
}
const configPath = args[configIndex + 1];
const config = JSON.parse(fs.readFileSync(configPath, "utf8"));

const secrets = {
  matrixToken: process.env.MATRIX_ACCESS_TOKEN || "",
  matrixRegistrationToken: process.env.MATRIX_REGISTRATION_TOKEN || "",
  telegramToken: process.env.TELEGRAM_BOT_TOKEN || "",
  sharedSecret: process.env.BRIDGE_SHARED_SECRET || "",
};

for (const [name, value] of Object.entries(secrets)) {
  if (!value) {
    console.error(`missing required environment variable for ${name}`);
    process.exit(2);
  }
}

const roomId = config.matrix.roomId;
const roomIdPath = encodeURIComponent(roomId);
const homeserver = config.matrix.homeserver.replace(/\/+$/, "");
const discourseBase = config.discourse.baseUrl.replace(/\/+$/, "");
const telegramApiBase = config.telegram.apiBase.replace(/\/+$/, "");
const matrixServerName =
  String(config.matrix.userId || "").split(":").slice(1).join(":") ||
  new URL(homeserver).hostname;

function redact(value) {
  let text = String(value);
  for (const secret of Object.values(secrets)) {
    if (secret) text = text.split(secret).join("[redacted]");
  }
  return text;
}

function log(...parts) {
  console.log(new Date().toISOString(), redact(parts.join(" ")));
}

function warn(...parts) {
  console.error(new Date().toISOString(), redact(parts.join(" ")));
}

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

const state = loadState();

function isPlainObject(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function loadState() {
  try {
    if (fs.existsSync(config.statePath)) {
      const parsed = JSON.parse(fs.readFileSync(config.statePath, "utf8"));
      return {
        matrixSince: typeof parsed.matrixSince === "string" ? parsed.matrixSince : null,
        telegramOffset: Number.isFinite(Number(parsed.telegramOffset))
          ? Number(parsed.telegramOffset)
          : 0,
        telegramInitialized: parsed.telegramInitialized === true,
        matrixVirtualUsers: isPlainObject(parsed.matrixVirtualUsers)
          ? parsed.matrixVirtualUsers
          : {},
        discourseProfiles: isPlainObject(parsed.discourseProfiles)
          ? parsed.discourseProfiles
          : {},
      };
    }
  } catch (error) {
    warn("could not read state:", error.message);
  }
  return {
    matrixSince: null,
    telegramOffset: 0,
    telegramInitialized: false,
    matrixVirtualUsers: {},
    discourseProfiles: {},
  };
}

function saveState() {
  try {
    fs.mkdirSync(path.dirname(config.statePath), { recursive: true, mode: 0o700 });
    const tmp = `${config.statePath}.tmp`;
    fs.writeFileSync(tmp, JSON.stringify(state), { mode: 0o600 });
    fs.renameSync(tmp, config.statePath);
  } catch (error) {
    warn("could not save state:", error.message);
  }
}

function originKey(platform, originId) {
  return `${platform}:${originId}`;
}

// ---- Virtual user naming --------------------------------------------------

function matrixOriginUsername(mxid) {
  const normalized = String(mxid).toLowerCase();
  const hash = crypto.createHash("sha256").update(normalized).digest("hex").slice(0, 8);
  let raw = normalized
    .replace(/^@/, "")
    .replace(/[:._-]+/g, "_")
    .replace(/[^a-z0-9]+/g, "_")
    .replace(/^_+|_+$/g, "");
  if (!raw) raw = "user";
  const prefix = "bridge_matrix_";
  const maxReadable = 60 - prefix.length - 1 - hash.length;
  let readable = raw.slice(0, maxReadable).replace(/_+$/g, "");
  if (!readable) readable = "user";
  return `${prefix}${readable}_${hash}`;
}

function virtualUsername(platform, originId) {
  if (platform === "matrix") return matrixOriginUsername(originId);
  const safe = String(originId)
    .replace(/[^0-9A-Za-z_.-]/g, "_")
    .slice(0, 50);
  return `bridge_${platform}_${safe}`;
}

function metadataSignature(profile) {
  const payload = {
    platform: profile.platform,
    originId: String(profile.originId),
    username: profile.username,
    name: profile.name,
  };
  if (profile.bio !== undefined) payload.bio = profile.bio;
  return crypto.createHash("sha256").update(JSON.stringify(payload)).digest("hex");
}

// ---- Media helpers --------------------------------------------------------

const IMAGE_EXTENSIONS = {
  "image/jpeg": "jpg",
  "image/png": "png",
  "image/webp": "webp",
  "image/gif": "gif",
};

function imageDimensions(bytes) {
  try {
    if (bytes.length >= 24 && bytes[0] === 0x89 && bytes.toString("ascii", 1, 4) === "PNG") {
      return { width: bytes.readUInt32BE(16), height: bytes.readUInt32BE(20) };
    }
    if (bytes.length >= 10 && bytes.toString("ascii", 0, 3) === "GIF") {
      return { width: bytes.readUInt16LE(6), height: bytes.readUInt16LE(8) };
    }
    if (bytes.length >= 4 && bytes[0] === 0xff && bytes[1] === 0xd8) {
      let offset = 2;
      while (offset + 9 < bytes.length) {
        if (bytes[offset] !== 0xff) {
          offset += 1;
          continue;
        }
        const marker = bytes[offset + 1];
        offset += 2;
        if (
          marker === 0xd8 ||
          marker === 0xd9 ||
          (marker >= 0xd0 && marker <= 0xd7) ||
          marker === 0xff
        ) {
          continue;
        }
        if (offset + 2 > bytes.length) break;
        const length = bytes.readUInt16BE(offset);
        if (length < 2) break;
        if (
          (marker >= 0xc0 && marker <= 0xc3) ||
          (marker >= 0xc5 && marker <= 0xc7) ||
          (marker >= 0xc9 && marker <= 0xcb) ||
          (marker >= 0xcd && marker <= 0xcf)
        ) {
          if (offset + 7 <= bytes.length) {
            return {
              height: bytes.readUInt16BE(offset + 3),
              width: bytes.readUInt16BE(offset + 5),
            };
          }
        }
        offset += length;
      }
    }
    if (
      bytes.length >= 30 &&
      bytes.toString("ascii", 0, 4) === "RIFF" &&
      bytes.toString("ascii", 8, 12) === "WEBP"
    ) {
      const chunk = bytes.toString("ascii", 12, 16);
      if (chunk === "VP8X") {
        return { width: 1 + bytes.readUIntLE(24, 3), height: 1 + bytes.readUIntLE(27, 3) };
      }
      if (chunk === "VP8L" && bytes.length >= 25) {
        const bits = bytes.readUInt32LE(21);
        return { width: (bits & 0x3fff) + 1, height: ((bits >> 14) & 0x3fff) + 1 };
      }
      if (chunk === "VP8 " && bytes.length >= 30) {
        return {
          width: bytes.readUInt16LE(26) & 0x3fff,
          height: bytes.readUInt16LE(28) & 0x3fff,
        };
      }
    }
  } catch {
    // ignore malformed image data
  }
  return { width: undefined, height: undefined };
}

function safeFilename(name, contentType, fallbackBase = "attachment") {
  const normalizedType = IMAGE_EXTENSIONS[contentType]
    ? contentType
    : guessImageType(contentType, name);
  const ext = IMAGE_EXTENSIONS[normalizedType] || "bin";
  let base = path
    .basename(String(name || ""))
    .replace(/[^\w.\-]+/g, "_")
    .replace(/^_+|_+$/g, "");
  if (!base) base = `${fallbackBase}.${ext}`;
  if (!path.extname(base)) base = `${base}.${ext}`;
  return base.slice(0, 120);
}

function makeMedia(bytes, contentType, { filename, width, height } = {}) {
  const resolvedType = guessImageType(contentType, filename);
  const dimensions = imageDimensions(bytes);
  return {
    bytes,
    contentType: resolvedType,
    filename: safeFilename(filename, resolvedType),
    width: Number(width) || dimensions.width || null,
    height: Number(height) || dimensions.height || null,
  };
}

// ---- Matrix ---------------------------------------------------------------

let matrixUserId = null;
let matrixJoined = false;
let skipMatrixRoomOnce = false;
const matrixNames = new Map();
const matrixVirtualSyncLoops = new Set();

async function matrixRequest(
  method,
  endpoint,
  body,
  { token = secrets.matrixToken, timeoutMs = 30000, rawBody, contentType } = {},
) {
  const headers = {};
  if (token) headers.Authorization = `Bearer ${token}`;
  let payload;
  if (rawBody !== undefined) {
    payload = rawBody;
    if (contentType) headers["Content-Type"] = contentType;
  } else if (body !== undefined) {
    headers["Content-Type"] = "application/json";
    payload = JSON.stringify(body);
  }
  const response = await fetch(`${homeserver}${endpoint}`, {
    method,
    headers,
    body: payload,
    signal: AbortSignal.timeout(timeoutMs),
  });
  const text = await response.text();
  let data = {};
  if (text) {
    try {
      data = JSON.parse(text);
    } catch {
      data = { raw: text };
    }
  }
  if (!response.ok) {
    const error = new Error(
      `Matrix ${method} ${endpoint}: HTTP ${response.status} ${JSON.stringify(data).slice(0, 200)}`,
    );
    error.status = response.status;
    error.data = data;
    throw error;
  }
  return data;
}

async function resolveMatrixIdentity() {
  const data = await matrixRequest("GET", "/_matrix/client/v3/account/whoami");
  if (!data.user_id) throw new Error("Matrix whoami returned no user_id");
  if (config.matrix.userId && data.user_id !== config.matrix.userId) {
    throw new Error(
      `Matrix token belongs to ${data.user_id}, expected ${config.matrix.userId}`,
    );
  }
  return data.user_id;
}

function localpartOf(userId) {
  return String(userId || "").replace(/^@/, "").split(":")[0];
}

function isVirtualMatrixUserId(userId) {
  const match = /^@(bridge_(?:telegram|discourse)_[^:]*):(.+)$/.exec(String(userId || ""));
  return Boolean(match && match[2] === matrixServerName);
}

function rememberMatrixMember(event) {
  if (event.type !== "m.room.member") return;
  if (!event.state_key) return;
  if (event.content?.membership === "join") {
    matrixNames.set(
      event.state_key,
      event.content?.displayname || localpartOf(event.state_key),
    );
  } else if (event.content?.membership === "leave" || event.content?.membership === "ban") {
    matrixNames.delete(event.state_key);
  }
}

function matrixName(userId) {
  return matrixNames.get(userId) || localpartOf(userId) || "unknown";
}

async function tryJoinMatrixRoom(skipHistory = false) {
  if (matrixJoined) return true;
  try {
    await matrixRequest(
      "POST",
      `/_matrix/client/v3/rooms/${roomIdPath}/join`,
      {},
      { timeoutMs: 15000 },
    );
    matrixJoined = true;
    if (skipHistory) skipMatrixRoomOnce = true;
    log("joined Matrix room");
    return true;
  } catch (error) {
    if (error.status === 403) {
      log("not joined to Matrix room yet (waiting for invite)");
    } else {
      warn("could not join Matrix room:", error.message);
    }
    return false;
  }
}

async function downloadMatrixMedia(mxcUri, token = secrets.matrixToken) {
  const match = /^mxc:\/\/([^/]+)\/(.+)$/.exec(String(mxcUri || ""));
  if (!match) return null;
  const [, serverName, mediaId] = match;
  const endpoints = [
    `/_matrix/client/v1/media/download/${encodeURIComponent(serverName)}/${encodeURIComponent(mediaId)}`,
    `/_matrix/media/v3/download/${encodeURIComponent(serverName)}/${encodeURIComponent(mediaId)}?allow_remote=true`,
  ];
  let lastError = null;
  for (const endpoint of endpoints) {
    try {
      const headers = {};
      if (token) headers.Authorization = `Bearer ${token}`;
      const response = await fetch(`${homeserver}${endpoint}`, {
        headers,
        signal: AbortSignal.timeout(20000),
      });
      if (!response.ok) {
        lastError = new Error(`Matrix media HTTP ${response.status}`);
        continue;
      }
      const lengths = response.headers.get("content-length");
      if (lengths && Number(lengths) > 8 * 1024 * 1024) {
        throw new Error("Matrix media too large");
      }
      const bytes = Buffer.from(await response.arrayBuffer());
      if (bytes.length === 0) throw new Error("Matrix media is empty");
      if (bytes.length > 8 * 1024 * 1024) throw new Error("Matrix media too large");
      return {
        bytes,
        contentType: response.headers.get("content-type") || "image/png",
      };
    } catch (error) {
      lastError = error;
    }
  }
  if (lastError) throw lastError;
  return null;
}

async function normalizeMatrixEvent(event) {
  const content = event.content || {};
  if (event.type === "m.sticker") {
    if (!content.url) return null;
    const media = await downloadMatrixMedia(content.url);
    if (!media) return null;
    const mime = String(content.info?.mimetype || "");
    const contentType = mime.startsWith("image/") ? mime : media.contentType;
    return {
      kind: "sticker",
      text: "",
      media: makeMedia(media.bytes, contentType, {
        filename: content.body || `sticker-${event.event_id}`,
        width: content.info?.w,
        height: content.info?.h,
      }),
    };
  }
  if (event.type !== "m.room.message") return null;
  const msgtype = content.msgtype;
  if (msgtype === "m.text" || msgtype === "m.notice") {
    const text = String(content.body ?? "");
    if (!text) return null;
    return { kind: "text", text, media: null };
  }
  if (
    msgtype === "m.image" ||
    (msgtype === "m.file" && String(content.info?.mimetype || "").startsWith("image/"))
  ) {
    const url = content.url || content.file?.url;
    if (!url) return null;
    const media = await downloadMatrixMedia(url);
    if (!media) return null;
    const mime = String(content.info?.mimetype || "");
    const contentType = mime.startsWith("image/") ? mime : media.contentType;
    return {
      kind: "image",
      text: "",
      media: makeMedia(media.bytes, contentType, {
        filename: content.body || `matrix-${event.event_id}`,
        width: content.info?.w,
        height: content.info?.h,
      }),
    };
  }
  return null;
}

async function fetchMatrixOriginProfile(userId, fallbackName) {
  const profile = {
    platform: "matrix",
    originId: userId,
    username: matrixOriginUsername(userId),
    name: fallbackName || localpartOf(userId) || userId,
    bio: undefined,
    avatar: undefined,
  };
  try {
    const data = await matrixRequest(
      "GET",
      `/_matrix/client/v3/profile/${encodeURIComponent(userId)}`,
    );
    if (typeof data.displayname === "string" && data.displayname.trim()) {
      profile.name = data.displayname;
    }
    const bioValue = data["m.bio"] !== undefined ? data["m.bio"] : data.bio;
    if (typeof bioValue === "string") profile.bio = bioValue;
    else if (bioValue === null) profile.bio = "";
    if (typeof data.avatar_url === "string" && data.avatar_url) {
      try {
        const media = await downloadMatrixMedia(data.avatar_url, secrets.matrixToken);
        if (media) {
          profile.avatar = {
            source: data.avatar_url,
            contentType: media.contentType,
            bytes: media.bytes,
          };
        }
      } catch (error) {
        warn(`could not download Matrix avatar for ${userId}:`, error.message);
      }
    } else if (data.avatar_url === undefined || data.avatar_url === null || data.avatar_url === "") {
      profile.avatar = null;
    }
  } catch (error) {
    warn(`could not fetch Matrix profile for ${userId}:`, error.message);
  }
  return profile;
}

function virtualRegistrationPassword(key) {
  return crypto
    .createHmac("sha256", secrets.matrixRegistrationToken)
    .update(`matrix-virtual-user-password:${key}`)
    .digest("base64url");
}

async function registerMatrixVirtualAccount(key, rec, localpart) {
  const password = virtualRegistrationPassword(key);
  let data;
  try {
    data = await matrixRequest(
      "POST",
      "/_matrix/client/v3/register?kind=user",
      {
        username: localpart,
        password,
        auth: {
          type: "m.login.registration_token",
          token: secrets.matrixRegistrationToken,
        },
        initial_device_display_name: "matrix-relay-bridge virtual user",
      },
      { token: null, timeoutMs: 20000 },
    );
  } catch (error) {
    const errcode = error.data?.errcode;
    const message = String(error.message || "");
    if (errcode === "M_USER_IN_USE" || /in use/i.test(message)) {
      data = await matrixRequest(
        "POST",
        "/_matrix/client/v3/login",
        {
          type: "m.login.password",
          identifier: { type: "m.id.user", user: localpart },
          password,
          initial_device_display_name: "matrix-relay-bridge virtual user",
        },
        { token: null, timeoutMs: 20000 },
      );
    } else {
      throw error;
    }
  }
  if (!data.access_token || !data.user_id) {
    throw new Error(`could not obtain Matrix token for ${localpart}`);
  }
  rec.userId = data.user_id;
  rec.token = data.access_token;
  rec.roomJoined = false;
  saveState();
  startMatrixVirtualSyncLoop(key);
  log(`registered Matrix virtual user ${rec.userId}`);
  return rec;
}

async function refreshMatrixVirtualToken(key, rec) {
  const localpart = localpartOf(rec.userId);
  const data = await matrixRequest(
    "POST",
    "/_matrix/client/v3/login",
    {
      type: "m.login.password",
      identifier: { type: "m.id.user", user: localpart },
      password: virtualRegistrationPassword(key),
      initial_device_display_name: "matrix-relay-bridge virtual user",
    },
    { token: null, timeoutMs: 20000 },
  );
  if (!data.access_token) {
    throw new Error(`could not refresh Matrix token for ${rec.userId}`);
  }
  rec.userId = data.user_id || rec.userId;
  rec.token = data.access_token;
  saveState();
  log(`refreshed Matrix virtual user token for ${rec.userId}`);
}

async function matrixVirtualRequest(key, rec, method, endpoint, body, opts = {}) {
  try {
    return await matrixRequest(method, endpoint, body, { ...opts, token: rec.token });
  } catch (error) {
    if (error.status !== 401) throw error;
    await refreshMatrixVirtualToken(key, rec);
    return await matrixRequest(method, endpoint, body, { ...opts, token: rec.token });
  }
}

async function ensureMatrixVirtualAccount(profile) {
  if (profile.platform !== "telegram" && profile.platform !== "discourse") {
    throw new Error(`unsupported Matrix virtual user origin: ${profile.platform}`);
  }
  const key = originKey(profile.platform, profile.originId);
  if (!isPlainObject(state.matrixVirtualUsers[key])) {
    state.matrixVirtualUsers[key] = {};
  }
  const rec = state.matrixVirtualUsers[key];
  const localpart = virtualUsername(profile.platform, profile.originId);
  rec.userId ||= `@${localpart}:${matrixServerName}`;
  if (rec.token && rec.userId) return { key, rec };
  await registerMatrixVirtualAccount(key, rec, localpart);
  return { key, rec };
}

async function ensureMatrixVirtualRoomJoined(key, rec, force = false) {
  if (rec.roomJoined && !force) return;
  try {
    await matrixVirtualRequest(
      key,
      rec,
      "POST",
      `/_matrix/client/v3/rooms/${roomIdPath}/join`,
      {},
      { timeoutMs: 15000 },
    );
    rec.roomJoined = true;
    saveState();
    return;
  } catch (error) {
    if (error.status !== 403 && error.data?.errcode !== "M_FORBIDDEN") throw error;
  }
  try {
    await matrixRequest(
      "POST",
      `/_matrix/client/v3/rooms/${roomIdPath}/invite`,
      { user_id: rec.userId },
      { timeoutMs: 15000 },
    );
  } catch (error) {
    if (error.status !== 400 && error.status !== 409) {
      warn(`could not invite Matrix virtual user ${rec.userId}:`, error.message);
    }
  }
  await matrixVirtualRequest(
    key,
    rec,
    "POST",
    `/_matrix/client/v3/rooms/${roomIdPath}/join`,
    {},
    { timeoutMs: 15000 },
  );
  rec.roomJoined = true;
  saveState();
  log(`joined Matrix virtual user ${rec.userId} to target room`);
}

async function syncMatrixVirtualProfile(key, rec, profile) {
  const encodedUser = encodeURIComponent(rec.userId);
  const metaSig = metadataSignature(profile);
  if (rec.metaSignature !== metaSig) {
    if (profile.name) {
      await matrixVirtualRequest(
        key,
        rec,
        "PUT",
        `/_matrix/client/v3/profile/${encodedUser}/displayname`,
        { displayname: profile.name },
        { timeoutMs: 15000 },
      );
    }
    if (profile.bio !== undefined) {
      if (profile.bio) {
        await matrixVirtualRequest(
          key,
          rec,
          "PUT",
          `/_matrix/client/v3/profile/${encodedUser}/m.bio`,
          { "m.bio": profile.bio },
          { timeoutMs: 15000 },
        );
      } else {
        await matrixVirtualRequest(
          key,
          rec,
          "DELETE",
          `/_matrix/client/v3/profile/${encodedUser}/m.bio`,
          undefined,
          { timeoutMs: 15000 },
        );
      }
    }
    rec.metaSignature = metaSig;
    saveState();
  }

  if (profile.avatar === null) {
    if (!rec.avatarSynced || rec.avatarSource !== null) {
      try {
        await matrixVirtualRequest(
          key,
          rec,
          "DELETE",
          `/_matrix/client/v3/profile/${encodedUser}/avatar_url`,
          undefined,
          { timeoutMs: 15000 },
        );
      } catch (error) {
        if (error.status !== 404) throw error;
      }
      rec.avatarSynced = true;
      rec.avatarSource = null;
      saveState();
    }
  } else if (profile.avatar && profile.avatar.bytes) {
    if (!rec.avatarSynced || rec.avatarSource !== profile.avatar.source) {
      const upload = await matrixVirtualRequest(
        key,
        rec,
        "POST",
        "/_matrix/media/v3/upload?filename=avatar",
        undefined,
        {
          rawBody: profile.avatar.bytes,
          contentType: profile.avatar.contentType || "image/png",
          timeoutMs: 20000,
        },
      );
      if (!upload?.content_uri) {
        throw new Error("Matrix media upload returned no content_uri");
      }
      await matrixVirtualRequest(
        key,
        rec,
        "PUT",
        `/_matrix/client/v3/profile/${encodedUser}/avatar_url`,
        { avatar_url: upload.content_uri },
        { timeoutMs: 15000 },
      );
      rec.avatarSynced = true;
      rec.avatarSource = profile.avatar.source;
      saveState();
    }
  }
}

async function ensureMatrixVirtualUser(profile) {
  const { key, rec } = await ensureMatrixVirtualAccount(profile);
  await ensureMatrixVirtualRoomJoined(key, rec);
  await syncMatrixVirtualProfile(key, rec, profile);
  return { key, rec };
}

function encodeMatrixTxnId(txnBase) {
  return encodeURIComponent(
    String(txnBase).replace(/[^A-Za-z0-9._\-]/g, "_").slice(0, 120) || crypto.randomUUID(),
  );
}

function matrixMediaInfo(media, kind) {
  const info = { mimetype: media.contentType, size: media.bytes.length };
  if (media.width) info.w = media.width;
  if (media.height) info.h = media.height;
  if (kind === "sticker") {
    info.w ||= 512;
    info.h ||= 512;
  }
  return info;
}

async function sendMatrixAsVirtual(profile, message, txnBase) {
  const { key, rec } = await ensureMatrixVirtualUser(profile);
  const sendEvent = async (content, eventType, suffix = "") => {
    const txnId = encodeMatrixTxnId(`${txnBase}${suffix}`);
    const send = () =>
      matrixVirtualRequest(
        key,
        rec,
        "PUT",
        `/_matrix/client/v3/rooms/${roomIdPath}/send/${eventType}/${txnId}`,
        content,
        { timeoutMs: 20000 },
      );
    try {
      return await send();
    } catch (error) {
      if (error.status === 403 || error.status === 404) {
        rec.roomJoined = false;
        await ensureMatrixVirtualRoomJoined(key, rec, true);
        return await send();
      }
      throw error;
    }
  };

  if (message.media) {
    const upload = await matrixVirtualRequest(
      key,
      rec,
      "POST",
      `/_matrix/media/v3/upload?filename=${encodeURIComponent(message.media.filename)}`,
      undefined,
      {
        rawBody: message.media.bytes,
        contentType: message.media.contentType,
        timeoutMs: 20000,
      },
    );
    if (!upload?.content_uri) {
      throw new Error("Matrix media upload returned no content_uri");
    }
    const info = matrixMediaInfo(message.media, message.kind);
    if (message.kind === "sticker") {
      try {
        const result = await sendEvent(
          { body: message.media.filename, url: upload.content_uri, info },
          "m.sticker",
        );
        log("sent Matrix sticker as", rec.userId, result.event_id);
        return result.event_id;
      } catch (error) {
        warn(
          `Matrix sticker send failed for ${rec.userId}; sending as image:`,
          error.message,
        );
      }
    }
    const result = await sendEvent({
      msgtype: "m.image",
      body: message.media.filename,
      url: upload.content_uri,
      info,
    }, "m.room.message");
    log("sent Matrix image as", rec.userId, result.event_id);
    return result.event_id;
  }

  const text = String(message.text ?? "");
  if (!text) throw new Error("cannot send empty Matrix message");
  const result = await sendEvent({ msgtype: "m.text", body: text }, "m.room.message");
  log("sent Matrix message as", rec.userId, result.event_id);
  return result.event_id;
}

async function sendMatrix(text, txnBase) {
  const txnId = encodeMatrixTxnId(txnBase);
  const send = () =>
    matrixRequest(
      "PUT",
      `/_matrix/client/v3/rooms/${roomIdPath}/send/m.room.message/${txnId}`,
      { msgtype: "m.text", body: text },
      { timeoutMs: 15000 },
    );
  try {
    const result = await send();
    log("sent Matrix message", result.event_id);
    return result.event_id;
  } catch (error) {
    if (error.status === 403 || error.status === 404) {
      matrixJoined = false;
      if (await tryJoinMatrixRoom()) {
        const result = await send();
        log("sent Matrix message", result.event_id);
        return result.event_id;
      }
    }
    throw error;
  }
}

async function leaveMatrixVirtualRoom(key, rec, otherRoomId, kind) {
  try {
    await matrixVirtualRequest(
      key,
      rec,
      "POST",
      `/_matrix/client/v3/rooms/${encodeURIComponent(otherRoomId)}/leave`,
      {},
      { timeoutMs: 15000 },
    );
    log(`Matrix virtual user ${rec.userId} rejected ${kind} ${otherRoomId}`);
  } catch (error) {
    if (error.status !== 403 && error.status !== 404) {
      warn(
        `could not reject ${kind} ${otherRoomId} for ${rec.userId}:`,
        error.message,
      );
    }
  }
}

function startMatrixVirtualSyncLoop(key) {
  if (matrixVirtualSyncLoops.has(key)) return;
  matrixVirtualSyncLoops.add(key);
  void matrixVirtualSyncLoop(key);
}

async function matrixVirtualSyncLoop(key) {
  let since = null;
  let filter = null;
  while (true) {
    const rec = state.matrixVirtualUsers[key];
    if (!rec?.token || !rec?.userId) {
      await sleep(5000);
      continue;
    }
    try {
      if (!filter) {
        const filterObj = {
          presence: { not_types: ["*"] },
          account_data: { not_types: ["*"] },
          room: {
            timeline: { limit: 0 },
            state: { limit: 0 },
            ephemeral: { limit: 0 },
            account_data: { limit: 0 },
            include_leave: false,
          },
        };
        filter = encodeURIComponent(JSON.stringify(filterObj));
      }
      const sincePart = since ? `&since=${encodeURIComponent(since)}` : "";
      const response = await fetch(
        `${homeserver}/_matrix/client/v3/sync?timeout=30000&set_presence=offline${sincePart}&filter=${filter}`,
        {
          headers: { Authorization: `Bearer ${rec.token}` },
          signal: AbortSignal.timeout(45000),
        },
      );
      if (response.status === 401) {
        await refreshMatrixVirtualToken(key, rec);
        continue;
      }
      const text = await response.text();
      if (!response.ok) {
        throw new Error(`Matrix virtual sync HTTP ${response.status}: ${text.slice(0, 200)}`);
      }
      const data = text ? JSON.parse(text) : {};

      for (const inviteRoomId of Object.keys(data.rooms?.invite || {})) {
        if (inviteRoomId === roomId) {
          try {
            await matrixVirtualRequest(
              key,
              rec,
              "POST",
              `/_matrix/client/v3/rooms/${roomIdPath}/join`,
              {},
              { timeoutMs: 15000 },
            );
            rec.roomJoined = true;
          } catch (error) {
            warn(`could not join target room for ${rec.userId}:`, error.message);
          }
        } else {
          await leaveMatrixVirtualRoom(key, rec, inviteRoomId, "invite");
        }
      }

      for (const joinedRoomId of Object.keys(data.rooms?.join || {})) {
        if (joinedRoomId !== roomId) {
          await leaveMatrixVirtualRoom(key, rec, joinedRoomId, "room");
        }
      }

      if (data.next_batch) since = data.next_batch;
    } catch (error) {
      warn(`Matrix virtual sync for ${rec.userId || key} failed:`, error.message);
      await sleep(5000);
    }
  }
}

function startAllMatrixVirtualSyncLoops() {
  for (const [key, rec] of Object.entries(state.matrixVirtualUsers)) {
    if (rec?.userId && rec?.token) startMatrixVirtualSyncLoop(key);
  }
}

// ---- Telegram -------------------------------------------------------------

let telegramBot = null;

async function telegramRequest(method, params = {}, timeoutMs = 40000) {
  const url = `${telegramApiBase}/bot${secrets.telegramToken}/${method}`;
  while (true) {
    const response = await fetch(url, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(params),
      signal: AbortSignal.timeout(timeoutMs),
    });
    const text = await response.text();
    let data = {};
    try {
      data = text ? JSON.parse(text) : {};
    } catch {
      data = { raw: text };
    }
    if (response.status === 429) {
      const retryAfter = Number(data.parameters?.retry_after ?? 5);
      warn(`Telegram rate limited; retrying in ${retryAfter}s`);
      await sleep(retryAfter * 1000);
      continue;
    }
    if (!response.ok || data.ok === false) {
      throw new Error(
        `Telegram ${method}: HTTP ${response.status} ${data.description || JSON.stringify(data).slice(0, 200)}`,
      );
    }
    return data.result;
  }
}

function telegramName(user) {
  if (!user) return "unknown";
  const full = [user.first_name, user.last_name].filter(Boolean).join(" ").trim();
  return full || user.username || String(user.id ?? "unknown");
}

function guessImageType(contentType, filePath = "") {
  const type = String(contentType || "").split(";")[0].trim().toLowerCase();
  if (type.startsWith("image/")) return type;
  const ext = path.extname(String(filePath || "")).toLowerCase();
  if (ext === ".jpg" || ext === ".jpeg") return "image/jpeg";
  if (ext === ".webp") return "image/webp";
  if (ext === ".gif") return "image/gif";
  return "image/png";
}

async function fetchTelegramOriginProfile(from) {
  const originId = String(from?.id ?? "");
  if (!originId) throw new Error("Telegram message has no sender id");
  const profile = {
    platform: "telegram",
    originId,
    username: virtualUsername("telegram", originId),
    name: telegramName(from),
    bio: undefined,
    avatar: undefined,
  };

  try {
    const chat = await telegramRequest("getChat", { chat_id: from.id }, 15000);
    profile.bio = typeof chat?.bio === "string" ? chat.bio : "";
  } catch (error) {
    warn(`could not fetch Telegram bio for ${originId}:`, error.message);
  }

  try {
    const photos = await telegramRequest(
      "getUserProfilePhotos",
      { user_id: from.id, limit: 1 },
      15000,
    );
    const sizes = photos?.photos?.[0];
    if (!sizes || sizes.length === 0) {
      profile.avatar = null;
    } else {
      const chosen = [...sizes].sort((a, b) => {
        const areaDiff = (b.width * b.height) - (a.width * a.height);
        return areaDiff !== 0 ? areaDiff : (b.file_size || 0) - (a.file_size || 0);
      })[0];
      const file = await telegramRequest("getFile", { file_id: chosen.file_id }, 15000);
      if (!file?.file_path) throw new Error("Telegram getFile returned no file_path");
      const response = await fetch(
        `${telegramApiBase}/file/bot${secrets.telegramToken}/${file.file_path}`,
        { signal: AbortSignal.timeout(20000) },
      );
      if (!response.ok) throw new Error(`Telegram file HTTP ${response.status}`);
      const bytes = Buffer.from(await response.arrayBuffer());
      if (bytes.length === 0) throw new Error("Telegram profile photo is empty");
      if (bytes.length > 8 * 1024 * 1024) throw new Error("Telegram profile photo too large");
      profile.avatar = {
        source: String(chosen.file_unique_id || chosen.file_id),
        contentType: guessImageType(response.headers.get("content-type"), file.file_path),
        bytes,
      };
    }
  } catch (error) {
    warn(`could not fetch Telegram profile photo for ${originId}:`, error.message);
  }

  return profile;
}

async function downloadTelegramFile(fileId, maxBytes = 8 * 1024 * 1024) {
  const file = await telegramRequest("getFile", { file_id: fileId }, 15000);
  if (!file?.file_path) throw new Error("Telegram getFile returned no file_path");
  const response = await fetch(
    `${telegramApiBase}/file/bot${secrets.telegramToken}/${file.file_path}`,
    { signal: AbortSignal.timeout(30000) },
  );
  if (!response.ok) throw new Error(`Telegram file HTTP ${response.status}`);
  const lengths = response.headers.get("content-length");
  if (lengths && Number(lengths) > maxBytes) throw new Error("Telegram media too large");
  const bytes = Buffer.from(await response.arrayBuffer());
  if (bytes.length === 0) throw new Error("Telegram media is empty");
  if (bytes.length > maxBytes) throw new Error("Telegram media too large");
  return {
    bytes,
    contentType: response.headers.get("content-type") || "",
    filePath: file.file_path,
  };
}

function formatTelegramPoll(poll, chatId, messageId) {
  const total = Number(poll?.total_voter_count || 0);
  const lines = [`📊 投票：${poll?.question || "投票"}`];
  const traits = [];
  traits.push(poll?.type === "quiz" ? "测验" : "投票");
  traits.push(poll?.is_anonymous ? "匿名" : "公开");
  traits.push(poll?.allows_multiple_answers ? "多选" : "单选");
  if (poll?.is_closed) traits.push("已结束");
  lines.push(`（${traits.join(" · ")}）`);
  for (const [index, option] of (poll?.options || []).entries()) {
    const voters = Number(option?.voter_count || 0);
    const percent = total > 0 ? Math.round((voters / total) * 100) : 0;
    lines.push(`${index + 1}. ${option?.text ?? ""} — ${voters} 票 (${percent}%)`);
  }
  lines.push(`总投票人数：${total}`);
  const internalChatId = String(chatId || "").replace(/^-100/, "");
  if (internalChatId && messageId) {
    lines.push(`请在 Telegram 中投票：https://t.me/c/${internalChatId}/${messageId}`);
  }
  lines.push("（Telegram 不支持虚拟用户，此处仅同步当前结果，请在 Telegram 内投票）");
  return lines.join("\n");
}

async function normalizeTelegramMessage(message) {
  if (message.poll) {
    return {
      kind: "poll",
      text: formatTelegramPoll(message.poll, message.chat?.id, message.message_id),
      media: null,
    };
  }
  if (Array.isArray(message.photo) && message.photo.length > 0) {
    const chosen = [...message.photo].sort((a, b) => {
      const areaDiff = b.width * b.height - a.width * a.height;
      return areaDiff !== 0 ? areaDiff : (b.file_size || 0) - (a.file_size || 0);
    })[0];
    const file = await downloadTelegramFile(chosen.file_id);
    const contentType = file.contentType.startsWith("image/")
      ? file.contentType
      : "image/jpeg";
    return {
      kind: "image",
      text: String(message.caption || ""),
      media: makeMedia(file.bytes, contentType, {
        filename: `telegram-photo-${message.message_id}`,
        width: chosen.width,
        height: chosen.height,
      }),
    };
  }
  if (message.sticker) {
    const sticker = message.sticker;
    const thumb = sticker.thumbnail || sticker.thumb;
    const useThumb = sticker.is_animated || sticker.is_video;
    const fileId = useThumb ? thumb?.file_id : sticker.file_id || thumb?.file_id;
    if (!fileId) return null;
    const file = await downloadTelegramFile(fileId);
    const contentType = file.contentType.startsWith("image/")
      ? file.contentType
      : "image/webp";
    return {
      kind: "sticker",
      text: "",
      media: makeMedia(file.bytes, contentType, {
        filename: `sticker-telegram-${message.message_id}`,
        width: sticker.width,
        height: sticker.height,
      }),
    };
  }
  if (message.document) {
    const document = message.document;
    const mime = String(document.mime_type || "");
    const name = String(document.file_name || "");
    if (!mime.startsWith("image/") && !/\.(png|jpe?g|webp|gif)$/i.test(name)) {
      return null;
    }
    const file = await downloadTelegramFile(document.file_id);
    const contentType = mime.startsWith("image/") ? mime : file.contentType;
    return {
      kind: "image",
      text: String(message.caption || ""),
      media: makeMedia(file.bytes, contentType, {
        filename: name || `telegram-file-${message.message_id}`,
      }),
    };
  }
  const text = typeof message.text === "string" ? message.text : "";
  if (!text) return null;
  return { kind: "text", text, media: null };
}

async function telegramMultipart(method, fields, fileField, media, timeoutMs = 40000) {
  const url = `${telegramApiBase}/bot${secrets.telegramToken}/${method}`;
  while (true) {
    const form = new FormData();
    for (const [key, value] of Object.entries(fields)) {
      if (value === undefined || value === null) continue;
      form.append(key, typeof value === "string" ? value : JSON.stringify(value));
    }
    form.append(
      fileField,
      new Blob([media.bytes], { type: media.contentType || "application/octet-stream" }),
      media.filename,
    );
    const response = await fetch(url, {
      method: "POST",
      body: form,
      signal: AbortSignal.timeout(timeoutMs),
    });
    const text = await response.text();
    let data = {};
    try {
      data = text ? JSON.parse(text) : {};
    } catch {
      data = { raw: text };
    }
    if (response.status === 429) {
      const retryAfter = Number(data.parameters?.retry_after ?? 5);
      warn(`Telegram rate limited; retrying in ${retryAfter}s`);
      await sleep(retryAfter * 1000);
      continue;
    }
    if (!response.ok || data.ok === false) {
      throw new Error(
        `Telegram ${method}: HTTP ${response.status} ${data.description || JSON.stringify(data).slice(0, 200)}`,
      );
    }
    return data.result;
  }
}

async function sendTelegramText(text) {
  const chunks = splitText(text, 4000);
  let lastMessageId = null;
  for (const chunk of chunks) {
    const result = await telegramRequest(
      "sendMessage",
      {
        chat_id: config.telegram.chatId,
        text: chunk,
        link_preview_options: { is_disabled: true },
      },
      20000,
    );
    lastMessageId = result?.message_id ?? lastMessageId;
  }
  log("sent Telegram message", lastMessageId ?? "");
  return lastMessageId;
}

async function sendTelegramMedia(text, media) {
  const caption = text.length > 1024 ? null : text;
  const fields = { chat_id: config.telegram.chatId };
  if (caption) fields.caption = caption;
  let result;
  try {
    result = await telegramMultipart("sendPhoto", fields, "photo", media, 30000);
  } catch (error) {
    warn("Telegram sendPhoto failed; falling back to document:", error.message);
    result = await telegramMultipart("sendDocument", fields, "document", media, 30000);
  }
  log("sent Telegram media", result?.message_id ?? "");
  if (!caption) await sendTelegramText(text);
  return result?.message_id ?? null;
}

async function sendTelegramNormalized(prefix, message) {
  if (message.kind === "text" || message.kind === "poll") {
    return sendTelegramText(`${prefix} ${message.text}`);
  }
  if (message.media) {
    const label = message.kind === "sticker" ? "[贴纸]" : "[图片]";
    const text = message.text ? `${prefix} ${label} ${message.text}` : `${prefix} ${label}`;
    return sendTelegramMedia(text, message.media);
  }
  return null;
}

function splitText(text, limit) {
  const characters = Array.from(text);
  if (characters.length <= limit) return [text];
  const chunks = [];
  for (let i = 0; i < characters.length; i += limit) {
    chunks.push(characters.slice(i, i + limit).join(""));
  }
  return chunks;
}

async function telegramLoop() {
  while (true) {
    try {
      if (!telegramBot) {
        telegramBot = await telegramRequest("getMe", {}, 15000);
        log(`Telegram bot is @${telegramBot.username} (${telegramBot.id})`);
        if (telegramBot.can_read_all_group_messages === false) {
          warn(
            "Telegram bot privacy mode is enabled; disable it in BotFather or make the bot a group admin to receive all group messages",
          );
        }
        try {
          const member = await telegramRequest(
            "getChatMember",
            { chat_id: config.telegram.chatId, user_id: telegramBot.id },
            15000,
          );
          log(`Telegram bot membership in target chat: ${member?.status}`);
        } catch (error) {
          warn("could not inspect Telegram bot membership:", error.message);
        }
      }

      if (!state.telegramInitialized) {
        const latest = await telegramRequest(
          "getUpdates",
          { offset: -1, limit: 1, timeout: 0 },
          15000,
        );
        if (Array.isArray(latest) && latest.length > 0) {
          const latestId = Number(latest[latest.length - 1].update_id);
          if (Number.isFinite(latestId)) {
            state.telegramOffset = Math.max(Number(state.telegramOffset) || 0, latestId + 1);
          }
        }
        state.telegramInitialized = true;
        saveState();
        log("initialized Telegram update baseline at offset", state.telegramOffset);
      }

      const updates = await telegramRequest(
        "getUpdates",
        {
          offset: state.telegramOffset || 0,
          timeout: 30,
          allowed_updates: ["message"],
        },
        40000,
      );

      for (const update of updates || []) {
        state.telegramOffset = Math.max(
          Number(state.telegramOffset) || 0,
          Number(update.update_id || 0) + 1,
        );
        saveState();

        const message = update.message;
        if (!message) continue;
        if (String(message.chat?.id) !== String(config.telegram.chatId)) continue;
        if (message.from?.id === telegramBot.id || message.from?.is_bot) continue;

        const chatId = message.chat.id;
        const messageId = message.message_id;
        let profilePromise = null;
        const getProfile = () => {
          if (!profilePromise) {
            profilePromise = fetchTelegramOriginProfile(message.from).catch((error) => {
              warn(`could not fetch Telegram profile for ${message.from?.id}:`, error.message);
              return {
                platform: "telegram",
                originId: String(message.from?.id ?? ""),
                username: virtualUsername("telegram", String(message.from?.id ?? "")),
                name: telegramName(message.from),
                bio: undefined,
                avatar: undefined,
              };
            });
          }
          return profilePromise;
        };
        let normalizedPromise = null;
        const getNormalized = () => {
          if (!normalizedPromise) {
            normalizedPromise = normalizeTelegramMessage(message).catch((error) => {
              warn(
                `could not normalize Telegram message ${messageId}:`,
                error.message,
              );
              return null;
            });
          }
          return normalizedPromise;
        };

        enqueueTask(`telegram:${chatId}:${messageId}:matrix`, async () => {
          const normalized = await getNormalized();
          if (!normalized) return;
          const profile = await getProfile();
          await sendMatrixAsVirtual(
            profile,
            normalized,
            `telegram-${chatId}-${messageId}`,
          );
        });
        enqueueTask(`telegram:${chatId}:${messageId}:discourse`, async () => {
          const normalized = await getNormalized();
          if (!normalized) return;
          const profile = await getProfile();
          await sendDiscourseVirtualMessage(
            profile,
            normalized,
            `tg:${chatId}:${messageId}`,
          );
        });
      }
    } catch (error) {
      warn("Telegram poll failed:", error.message);
      await sleep(3000);
    }
  }
}

// ---- Discourse ------------------------------------------------------------

function signBody(body) {
  return `sha256=${crypto.createHmac("sha256", secrets.sharedSecret).update(body).digest("hex")}`;
}

function verifySignature(body, header) {
  if (!header) return false;
  const expected = signBody(body);
  const actual = String(header);
  if (expected.length !== actual.length) return false;
  return crypto.timingSafeEqual(Buffer.from(expected), Buffer.from(actual));
}

function discourseAvatarUrl(template) {
  if (!template) return null;
  let value = String(template).replace(/\{size\}/g, "240");
  if (/^https?:\/\//i.test(value)) return value;
  if (value.startsWith("//")) return `https:${value}`;
  return `${discourseBase}${value.startsWith("/") ? "" : "/"}${value}`;
}

async function fetchDiscourseOriginProfile(user) {
  const originId = String(user?.id ?? "");
  if (!originId) throw new Error("Discourse message has no user id");
  const profile = {
    platform: "discourse",
    originId,
    username: virtualUsername("discourse", originId),
    name: String(user.name || user.username || originId),
    bio: typeof user.bio === "string" ? user.bio : undefined,
    avatar: undefined,
  };
  const template = user.avatar_template;
  const url = discourseAvatarUrl(template);
  if (!url) {
    profile.avatar = null;
  } else {
    try {
      const response = await fetch(url, {
        headers: { "User-Agent": "matrix-relay-bridge/1.0" },
        signal: AbortSignal.timeout(20000),
      });
      if (!response.ok) throw new Error(`Discourse avatar HTTP ${response.status}`);
      const bytes = Buffer.from(await response.arrayBuffer());
      if (bytes.length === 0) throw new Error("Discourse avatar is empty");
      if (bytes.length > 8 * 1024 * 1024) throw new Error("Discourse avatar too large");
      profile.avatar = {
        source: String(template),
        contentType: guessImageType(response.headers.get("content-type"), url),
        bytes,
      };
    } catch (error) {
      warn(`could not fetch Discourse avatar for ${originId}:`, error.message);
    }
  }
  return profile;
}

async function postDiscourseInbound(payload) {
  const body = JSON.stringify(payload);
  return await fetch(`${discourseBase}/matrix-bridge/events`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "X-Liuxu-Bridge-Signature": signBody(body),
    },
    body,
    signal: AbortSignal.timeout(60000),
  });
}

function discourseUploadUrl(rawUrl) {
  let value = String(rawUrl || "");
  if (!value) return null;
  if (/^https?:\/\//i.test(value)) return value;
  if (value.startsWith("//")) return `https:${value}`;
  return `${discourseBase}${value.startsWith("/") ? "" : "/"}${value}`;
}

async function downloadDiscourseUploadAsMessage(upload, text = "") {
  const url = discourseUploadUrl(upload?.url || upload?.short_url);
  if (!url) return null;
  const response = await fetch(url, {
    headers: { "User-Agent": "matrix-relay-bridge/1.0" },
    signal: AbortSignal.timeout(30000),
  });
  if (!response.ok) throw new Error(`Discourse upload HTTP ${response.status}`);
  const lengths = response.headers.get("content-length");
  if (lengths && Number(lengths) > 8 * 1024 * 1024) {
    throw new Error("Discourse upload too large");
  }
  const bytes = Buffer.from(await response.arrayBuffer());
  if (bytes.length === 0) throw new Error("Discourse upload is empty");
  if (bytes.length > 8 * 1024 * 1024) throw new Error("Discourse upload too large");
  const headerType = response.headers.get("content-type") || "";
  const rawFilename =
    upload.original_filename || `discourse-${upload.id || "upload"}.${upload.extension || "png"}`;
  const isSticker =
    upload.kind === "sticker" || /^sticker[-_]/i.test(String(rawFilename));
  const filename =
    isSticker && !/^sticker[-_]/i.test(String(rawFilename))
      ? `sticker-${rawFilename}`
      : rawFilename;
  const contentType = headerType.startsWith("image/")
    ? headerType
    : guessImageType(headerType, filename);
  return {
    kind: isSticker ? "sticker" : "image",
    text: String(text || ""),
    media: makeMedia(bytes, contentType, {
      filename,
      width: upload.width,
      height: upload.height,
    }),
  };
}

async function syncDiscourseVirtualUser(profile) {
  if (profile.platform !== "telegram" && profile.platform !== "matrix") return;
  const key = originKey(profile.platform, profile.originId);
  const username = profile.username;
  const metaSig = metadataSignature(profile);
  const prev = state.discourseProfiles[key];
  const metaChanged = !prev || prev.username !== username || prev.metaSignature !== metaSig;

  let avatarAction = null;
  if (profile.avatar === null) {
    if (!prev?.avatarSynced || prev.avatarSource !== null) avatarAction = "clear";
  } else if (profile.avatar && profile.avatar.bytes) {
    if (!prev?.avatarSynced || prev.avatarSource !== profile.avatar.source) {
      avatarAction = "set";
    }
  }

  if (!metaChanged && !avatarAction) return;

  const profilePayload = {
    platform: profile.platform,
    origin_id: String(profile.originId),
    username,
    name: profile.name,
  };
  if (profile.bio !== undefined) profilePayload.bio = profile.bio;
  if (avatarAction === "clear") {
    profilePayload.avatar = null;
  } else if (avatarAction === "set") {
    profilePayload.avatar = {
      content_type: profile.avatar.contentType || "image/png",
      base64: profile.avatar.bytes.toString("base64"),
    };
  }

  const response = await postDiscourseInbound({
    event: "profile_updated",
    profile: profilePayload,
  });
  if (!response.ok) {
    const body = (await response.text()).slice(0, 200);
    throw new Error(`Discourse profile sync HTTP ${response.status}: ${body}`);
  }

  const next = state.discourseProfiles[key] || {};
  next.username = username;
  next.metaSignature = metaSig;
  if (avatarAction === "clear") {
    next.avatarSynced = true;
    next.avatarSource = null;
  } else if (avatarAction === "set") {
    next.avatarSynced = true;
    next.avatarSource = profile.avatar.source;
  }
  state.discourseProfiles[key] = next;
  saveState();
}

async function sendDiscourseVirtualMessage(profile, message, sourceId) {
  if (profile.platform !== "telegram" && profile.platform !== "matrix") {
    throw new Error(`unsupported Discourse virtual user origin: ${profile.platform}`);
  }
  await syncDiscourseVirtualUser(profile);
  const payload = {
    event: "message_created",
    source_id: sourceId,
    text: message.text || "",
    origin: {
      platform: profile.platform,
      id: String(profile.originId),
      username: profile.username,
    },
  };
  if (message.media) {
    const isSticker = message.kind === "sticker";
    const filename =
      isSticker && !/^sticker[-_]/i.test(message.media.filename)
        ? `sticker-${message.media.filename}`
        : message.media.filename;
    payload.attachment = {
      filename,
      content_type: message.media.contentType,
      base64: message.media.bytes.toString("base64"),
      kind: isSticker ? "sticker" : "image",
    };
  }
  let response = await postDiscourseInbound(payload);
  if (response.status === 404) {
    const key = originKey(profile.platform, profile.originId);
    if (state.discourseProfiles[key]) {
      delete state.discourseProfiles[key];
      saveState();
    }
    await syncDiscourseVirtualUser(profile);
    response = await postDiscourseInbound(payload);
  }
  if (!response.ok) {
    const body = (await response.text()).slice(0, 200);
    throw new Error(`Discourse inbound HTTP ${response.status}: ${body}`);
  }
  log("sent Discourse message", sourceId || "");
}

function readBody(request) {
  return new Promise((resolve, reject) => {
    let size = 0;
    const chunks = [];
    request.on("data", (chunk) => {
      size += chunk.length;
      if (size > 1024 * 1024) {
        reject(new Error("request body too large"));
        request.destroy();
        return;
      }
      chunks.push(chunk);
    });
    request.on("end", () => resolve(Buffer.concat(chunks).toString("utf8")));
    request.on("error", reject);
  });
}

const server = http.createServer(async (request, response) => {
  const pathname = String(request.url || "").split("?")[0];
  if (request.method !== "POST" || pathname !== "/discourse/events") {
    response.writeHead(404, { "Content-Type": "application/json" });
    response.end(JSON.stringify({ error: "not found" }));
    return;
  }

  let raw;
  try {
    raw = await readBody(request);
  } catch (error) {
    response.writeHead(413, { "Content-Type": "application/json" });
    response.end(JSON.stringify({ error: error.message }));
    return;
  }

  if (!verifySignature(raw, request.headers["x-liuxu-bridge-signature"])) {
    response.writeHead(401, { "Content-Type": "application/json" });
    response.end(JSON.stringify({ error: "invalid signature" }));
    return;
  }

  let payload;
  try {
    payload = JSON.parse(raw);
  } catch {
    response.writeHead(400, { "Content-Type": "application/json" });
    response.end(JSON.stringify({ error: "invalid JSON" }));
    return;
  }

  if (payload.event && payload.event !== "chat_message_created") {
    response.writeHead(202, { "Content-Type": "application/json" });
    response.end(JSON.stringify({ ok: true, ignored: true }));
    return;
  }

  const body = String(payload.text ?? "");
  const uploads = Array.isArray(payload.uploads)
    ? payload.uploads
        .filter(
          (upload) =>
            isPlainObject(upload) && Boolean(upload.url || upload.short_url),
        )
        .slice(0, 10)
    : [];
  if (!body && uploads.length === 0) {
    response.writeHead(400, { "Content-Type": "application/json" });
    response.end(JSON.stringify({ error: "text or upload is required" }));
    return;
  }

  const user = isPlainObject(payload.user) ? payload.user : {};
  const name = String(user.name || user.username || "unknown");
  const messageId = payload.message_id ?? crypto.randomUUID();
  let discourseProfilePromise = null;
  const getDiscourseProfile = () => {
    if (!discourseProfilePromise) {
      discourseProfilePromise = fetchDiscourseOriginProfile(user);
    }
    return discourseProfilePromise;
  };

  if (uploads.length === 0) {
    const message = { kind: "text", text: body, media: null };
    enqueueTask(`discourse:${messageId}:matrix`, async () => {
      const profile = await getDiscourseProfile();
      await sendMatrixAsVirtual(profile, message, `discourse-${messageId}`);
    });
    enqueueTask(`discourse:${messageId}:telegram`, () =>
      sendTelegramNormalized(`[Discourse · ${name}]`, message),
    );
  } else {
    for (const [index, upload] of uploads.entries()) {
      const uploadKey = upload.id ?? index;
      const caption = index === 0 ? body : "";
      const messagePromise = downloadDiscourseUploadAsMessage(upload, caption).catch(
        (error) => {
          warn(`could not download Discourse upload ${uploadKey}:`, error.message);
          return caption ? { kind: "text", text: caption, media: null } : null;
        },
      );
      enqueueTask(`discourse:${messageId}:upload:${uploadKey}:matrix`, async () => {
        const message = await messagePromise;
        if (!message) return;
        const profile = await getDiscourseProfile();
        await sendMatrixAsVirtual(
          profile,
          message,
          `discourse-${messageId}-${uploadKey}`,
        );
      });
      enqueueTask(
        `discourse:${messageId}:upload:${uploadKey}:telegram`,
        async () => {
          const message = await messagePromise;
          if (!message) return;
          await sendTelegramNormalized(`[Discourse · ${name}]`, message);
        },
      );
    }
  }

  response.writeHead(202, { "Content-Type": "application/json" });
  response.end(JSON.stringify({ ok: true }));
});

server.listen(config.http.port, config.http.host, () => {
  log(`Discourse bridge listening on ${config.http.host}:${config.http.port}`);
});

// ---- Outgoing queue -------------------------------------------------------

const taskQueue = [];
let taskWorkerRunning = false;

function enqueueTask(label, task, maxAttempts = 5) {
  taskQueue.push({ label, task, attempts: 0, maxAttempts });
  void runTaskWorker();
}

async function runTaskWorker() {
  if (taskWorkerRunning) return;
  taskWorkerRunning = true;
  while (taskQueue.length > 0) {
    const item = taskQueue[0];
    try {
      await item.task();
      taskQueue.shift();
    } catch (error) {
      item.attempts += 1;
      warn(
        `outgoing task ${item.label} failed (${item.attempts}/${item.maxAttempts}):`,
        error.message,
      );
      if (item.attempts >= item.maxAttempts) {
        taskQueue.shift();
      } else {
        await sleep(3000 * item.attempts);
      }
    }
  }
  taskWorkerRunning = false;
}

// ---- Start ----------------------------------------------------------------

async function matrixLoop() {
  while (true) {
    try {
      if (!matrixUserId) {
        matrixUserId = await resolveMatrixIdentity();
        log(`Matrix bot is ${matrixUserId}`);
      }

      const since = state.matrixSince
        ? `&since=${encodeURIComponent(state.matrixSince)}`
        : "";
      const response = await fetch(
        `${homeserver}/_matrix/client/v3/sync?timeout=30000${since}`,
        {
          headers: { Authorization: `Bearer ${secrets.matrixToken}` },
          signal: AbortSignal.timeout(45000),
        },
      );
      const text = await response.text();
      if (!response.ok) {
        throw new Error(`Matrix sync HTTP ${response.status}: ${text.slice(0, 200)}`);
      }
      const data = text ? JSON.parse(text) : {};
      const initialSync = !state.matrixSince;

      if (data.rooms?.invite?.[roomId]) {
        matrixJoined = false;
        await tryJoinMatrixRoom(true);
      }

      const room = data.rooms?.join?.[roomId];
      if (room) {
        matrixJoined = true;
        const skipRoom = initialSync || skipMatrixRoomOnce;
        skipMatrixRoomOnce = false;
        for (const event of room.state?.events || []) rememberMatrixMember(event);
        for (const event of room.timeline?.events || []) {
          rememberMatrixMember(event);
          if (event.type === "m.room.encrypted") {
            warn("Matrix room is encrypted; this bridge only handles unencrypted messages");
            continue;
          }
          const msgtype = event.content?.msgtype;
          const supportedMessage =
            event.type === "m.sticker" ||
            (event.type === "m.room.message" &&
              (msgtype === "m.text" ||
                msgtype === "m.notice" ||
                msgtype === "m.image" ||
                (msgtype === "m.file" &&
                  String(event.content?.info?.mimetype || "").startsWith("image/"))));
          if (
            skipRoom ||
            !supportedMessage ||
            event.sender === matrixUserId ||
            isVirtualMatrixUserId(event.sender)
          ) {
            continue;
          }
          const senderId = event.sender;
          const fallbackName = matrixName(senderId);
          let profilePromise = null;
          const getProfile = () => {
            if (!profilePromise) {
              profilePromise = fetchMatrixOriginProfile(senderId, fallbackName);
            }
            return profilePromise;
          };
          let normalizedPromise = null;
          const getNormalized = () => {
            if (!normalizedPromise) {
              normalizedPromise = normalizeMatrixEvent(event).catch((error) => {
                warn(
                  `could not normalize Matrix event ${event.event_id}:`,
                  error.message,
                );
                return null;
              });
            }
            return normalizedPromise;
          };
          enqueueTask(`matrix:${event.event_id}:telegram`, async () => {
            const message = await getNormalized();
            if (!message) return;
            const profile = await getProfile();
            await sendTelegramNormalized(`[Matrix · ${profile.name}]`, message);
          });
          enqueueTask(`matrix:${event.event_id}:discourse`, async () => {
            const message = await getNormalized();
            if (!message) return;
            const profile = await getProfile();
            await sendDiscourseVirtualMessage(profile, message, event.event_id);
          });
        }
      }

      if (data.next_batch) {
        state.matrixSince = data.next_batch;
        saveState();
      }
    } catch (error) {
      if (error.status === 401) {
        warn("Matrix sync rejected the access token");
      } else {
        warn("Matrix sync failed:", error.message);
      }
      await sleep(5000);
    }
  }
}

log("starting matrix-relay-bridge");
startAllMatrixVirtualSyncLoops();
void matrixLoop();
void telegramLoop();
