// Masks credentials in text before it reaches the model, the panel or the action log.
// The same list is copied into Extensions/ShieldPilot/Resources/background.js (API-key mode); keep them in sync.
export const SECRET_PATTERNS = [
  [/-----BEGIN [A-Z ]*PRIVATE KEY-----[\s\S]*?-----END [A-Z ]*PRIVATE KEY-----/g, '[redacted private key]'],
  [/\bsk-ant-[A-Za-z0-9_-]{20,}/g, '[redacted Anthropic key]'],
  [/\bsk-(?:proj-|svcacct-)?[A-Za-z0-9_-]{32,}/g, '[redacted API key]'],
  [/\b(?:gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{40,})/g, '[redacted GitHub token]'],
  [/\b(?:AKIA|ASIA)[A-Z0-9]{16}\b/g, '[redacted AWS key]'],
  [/\b[rsp]k_(?:live|test)_[A-Za-z0-9]{16,}/g, '[redacted Stripe key]'],
  [/\bwhsec_[A-Za-z0-9]{24,}/g, '[redacted webhook secret]'],
  [/\bxox[abposr]-[A-Za-z0-9-]{10,}|\bxapp-[A-Za-z0-9-]{10,}/g, '[redacted Slack token]'],
  [/\bhf_[A-Za-z0-9]{30,}/g, '[redacted Hugging Face token]'],
  [/\bAIza[0-9A-Za-z_-]{35}/g, '[redacted Google API key]'],
  [/\beyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}/g, '[redacted JWT]'],
  [/(\b[a-z][a-z0-9+.-]*:\/\/[^\s:@/]+:)[^\s@/]+@/gi, '$1[redacted]@'],
];
export function redact(text) {
  let s = String(text ?? '');
  for (const [re, to] of SECRET_PATTERNS) s = s.replace(re, to);
  return s;
}
