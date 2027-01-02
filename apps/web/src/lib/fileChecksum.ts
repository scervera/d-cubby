import SparkMD5 from 'spark-md5'

const CHUNK = 4 * 1024 * 1024

/**
 * The file's checksum as the server keeps it (base64 MD5). Read a few megabytes at a time, so
 * a large video stays out of memory and the page keeps responding. Browsers have no MD5 of
 * their own.
 */
export async function fileChecksum(file: Blob): Promise<string> {
  const md5 = new SparkMD5.ArrayBuffer()
  for (let offset = 0; offset < file.size; offset += CHUNK) md5.append(await file.slice(offset, offset + CHUNK).arrayBuffer())
  // end(true): the digest as a string with one character per byte, which btoa takes.
  return btoa(md5.end(true))
}
