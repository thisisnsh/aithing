/** Puts the phrase you'd lean on when reading aloud in an em, which is set lighter and in color. Returns HTML. */
export function stress(text: string, phrase?: string): string {
  const safe = (s: string) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;');
  if (!phrase) return safe(text);
  const at = text.indexOf(phrase);
  if (at < 0) throw new Error(`“${phrase}” isn't in “${text}”`);
  return `${safe(text.slice(0, at))}<em>${safe(phrase)}</em>${safe(text.slice(at + phrase.length))}`;
}
