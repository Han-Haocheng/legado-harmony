// TEMP syntax probe v3
export interface U1 { kind: 'a'; }
export interface U2 { kind: 'b'; x: string; }
export type U = U1 | U2;
// 1 union-contextual literal
export const u: U = { kind: 'a' };
// 2 definite assignment assertion
export class C1 { x!: string; }
// 3 optional class field (no initializer)
export class C2 { y?: string; }
// 4 tuple
export type Pair2 = [number, string];
export const pr: Pair2 = [1, 'a'];
// 5 function type in interface
export interface FnHolder { onTap?: (id: string) => void; }
// 6 empty class + instantiation
export class P {}
export const pv: P = new P();
// 7 field of union type with null
export class Holder { u: U | null = null; items: U[] = []; }
// 8 lambda default in class field
export class Holder2 { cb: ((id: number) => void) | null = null; }
