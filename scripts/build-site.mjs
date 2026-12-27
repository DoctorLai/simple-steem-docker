// Builds the website in dist/site from the Markdown files, so that there is only one version of the
// documentation. site/config.json has the pages and the Google AdSense settings.
import { execFileSync } from 'node:child_process';
import { mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { Marked } from 'marked';
import { gfmHeadingId } from 'marked-gfm-heading-id';

const root = path.resolve(import.meta.dirname, '..');
const output = path.join(root, 'dist/site');
const read = (file) => readFileSync(path.join(root, file), 'utf8');

const { url, adsense, keywords, pages } = JSON.parse(read('site/config.json'));
if (typeof adsense.enabled !== 'boolean') {
  throw new Error('site/config.json: adsense.enabled must be true or false');
}
if (adsense.enabled && !/^ca-pub-\d{16}$/.test(adsense.client)) {
  throw new Error('site/config.json: adsense.client must be ca-pub- followed by 16 digits');
}
const adsenseTag = `<script async src="https://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js?client=${adsense.client}" crossorigin="anonymous"></script>`;

const markdown = new Marked(gfmHeadingId(), {
  // Links between the published files lead to their pages, and links to other files lead to GitHub.
  walkTokens(token) {
    if (token.type !== 'link' || /^(\w+:|#)/.test(token.href)) return;
    const [file, anchor] = token.href.split('#');
    const page = pages.find(({ source }) => source === file);
    const target = page
      ? page.path || './'
      : `https://github.com/doctorlai/simple-steem-docker/blob/main/${file}`;
    token.href = anchor ? `${target}#${anchor}` : target;
  },
});

const escape = (text) =>
  text.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('"', '&quot;');
const template = read('site/template.html');
const version = execFileSync('git', ['log', '-1', '--format=%cs (%h)'], { cwd: root });

rmSync(output, { recursive: true, force: true });
mkdirSync(output, { recursive: true });
for (const page of pages) {
  // The badges and links at the top of the README are for GitHub.
  const text = read(page.source).replace(/\[!\[[\s\S]*?<\/details>/, '');
  const values = {
    title: escape(page.title),
    description: escape(page.description),
    keywords: escape(keywords),
    url: url + page.path,
    adsense: adsense.enabled ? adsenseTag : '',
    content: markdown.parse(text),
    version: version.toString().trim(),
  };
  const html = template.replace(/{{(\w+)}}/g, (_, name) => values[name]);
  writeFileSync(path.join(output, page.path || 'index.html'), html);
}
const locations = pages.map((page) => `  <url>\n    <loc>${url}${page.path}</loc>\n  </url>\n`);
writeFileSync(
  path.join(output, 'sitemap.xml'),
  `<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
${locations.join('')}</urlset>
`,
);
console.log(`Created ${pages.length} pages in dist/site.`);
