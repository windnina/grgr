const BASE = 'https://api.github.com';

interface GitHubFileResponse {
  sha: string;
  content: string;
}

// SHA 캐시 (파일당 현재 SHA 저장)
const shaCache: Record<string, string> = {};

// 타임아웃 fetch 헬퍼 (15초)
async function fetchWithTimeout(url: string, options: RequestInit, timeoutMs = 15000): Promise<Response> {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    return await fetch(url, { ...options, signal: controller.signal });
  } finally {
    clearTimeout(timer);
  }
}

export async function githubLoad<T>(
  token: string,
  owner: string,
  repo: string,
  branch: string,
  path: string,
): Promise<T | null> {
  try {
    const res = await fetchWithTimeout(
      `${BASE}/repos/${owner}/${repo}/contents/${path}?ref=${branch}`,
      { headers: { Authorization: `token ${token}`, Accept: 'application/vnd.github.v3+json' } },
    );
    if (res.status === 404) return null;
    if (!res.ok) throw new Error(`GitHub load failed: ${res.status}`);
    const data: GitHubFileResponse = await res.json();
    shaCache[path] = data.sha;
    // base64 → UTF-8 string (atob 단독 사용 시 한국어/일본어 깨짐 방지)
    // escape/decodeURIComponent 패턴 = btoa(unescape(encodeURIComponent(...))) 의 역변환
    const binary = atob(data.content.replace(/\n/g, ''));
    const text = decodeURIComponent(escape(binary));
    return JSON.parse(text) as T;
  } catch (e) {
    console.error('githubLoad error:', e);
    return null;
  }
}

export async function githubSave<T>(
  token: string,
  owner: string,
  repo: string,
  branch: string,
  path: string,
  data: T,
): Promise<void> {
  const content = btoa(unescape(encodeURIComponent(JSON.stringify(data, null, 2))));
  const body: Record<string, string> = {
    message: `update ${path}`,
    content,
    branch,
  };
  if (shaCache[path]) body.sha = shaCache[path];

  const res = await fetchWithTimeout(`${BASE}/repos/${owner}/${repo}/contents/${path}`, {
    method: 'PUT',
    headers: {
      Authorization: `token ${token}`,
      Accept: 'application/vnd.github.v3+json',
      'Content-Type': 'application/json',
    },
    body: JSON.stringify(body),
  });

  if (!res.ok) {
    const err = await res.json();
    throw new Error(`GitHub save failed: ${res.status} - ${JSON.stringify(err)}`);
  }

  const result = await res.json();
  shaCache[path] = result.content.sha;
}
