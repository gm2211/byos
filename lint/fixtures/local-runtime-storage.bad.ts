export const read = () => localStorage.getItem('token'); // violation
export const write = (token: string) => sessionStorage.setItem('token', token); // violation
export const open = () => indexedDB.open('tokens'); // violation
export const viaWindow = () => window.localStorage; // violation
export const viaGlobal = () => globalThis['sessionStorage']; // violation
export const viaDestructuring = () => {
  const { indexedDB: database } = self; // violation
  return database;
};
