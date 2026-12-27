export interface TokenStore {
  get(name: string): Promise<string | undefined>;
}
export const read = (store: TokenStore) => store.get('token');
export const origin = () => window.location.origin;
