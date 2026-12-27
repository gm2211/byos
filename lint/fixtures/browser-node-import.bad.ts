import { readFileSync } from 'node:fs'; // violation
import path from 'path'; // violation
import type { Socket } from 'net'; // violation
export { createHash } from 'crypto'; // violation
export const load = () => import('node:child_process'); // violation
export const legacy = () => require('fs/promises'); // violation
export { readFileSync, path };
export type Connection = Socket;
