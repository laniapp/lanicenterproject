/** Optional heavy dependency — may be missing when omitted from install. */
declare module '@imgly/background-removal-node' {
  export function removeBackground(
    image: Blob | Buffer | string,
    configuration?: Record<string, unknown>
  ): Promise<Blob>;
}
