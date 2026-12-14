// Masks emails, phones, cin tokens, and labeled personal lines before ai calls.
export function redactSensitiveText(
  input: string,
  maxChars = 4000,
): { redactedText: string; redactionCount: number } {
  let text = input ?? "";
  let count = 0;

  const replaceWithCount = (regex: RegExp, replacement: string) => {
    text = text.replace(regex, () => {
      count += 1;
      return replacement;
    });
  };

  replaceWithCount(
    /[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}/g,
    "[EMAIL]",
  );
  replaceWithCount(
    /(?:\+?\d{1,3}[\s.-]?)?(?:0[5-7]\d{8}|\d{2}[\s.-]?\d{2}[\s.-]?\d{2}[\s.-]?\d{2}[\s.-]?\d{2})/g,
    "[TELEPHONE]",
  );
  replaceWithCount(
    /\b(?:CIN|CNIE)\s*[:#-]?\s*[A-Z]{1,3}\d{4,10}\b/gi,
    "[CIN]",
  );
  replaceWithCount(
    /^(?:Nom|Prénom|Prenom|Adresse|الاسم(?:\s+الكامل)?|العنوان)\s*[:：].*$/gim,
    "[DONNEE_MASQUEE]",
  );

  const collapsed = text.replace(/[ \t]+/g, " ").replace(/\n{3,}/g, "\n\n").trim();
  const truncated =
    collapsed.length > maxChars ? collapsed.slice(0, maxChars) : collapsed;

  return { redactedText: truncated, redactionCount: count };
}
