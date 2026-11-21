import { createHash } from "node:crypto";

export function md5Encode(text: string): string {
  return createHash("md5").update(text, "utf8").digest("hex");
}

export function md5Encode16(text: string): string {
  return md5Encode(text).substring(8, 24);
}
