// Writes the first [surah, ayah] of each of the 604 Madani (Hafs) pages.
// Usage: node tool/quran/page_starts.mjs <quran-meta dist/hafs.js> <out.json>
import { writeFileSync } from 'node:fs';

const meta = await import(process.argv[2]);
const pages = meta.PageList.slice(1, 605).map((id) => meta.findSurahAyahByAyahId(id));
writeFileSync(process.argv[3], JSON.stringify(pages));
