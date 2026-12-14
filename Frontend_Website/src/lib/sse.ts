import { API_BASE_URL, getActiveToken, refreshAccessToken } from './api';

export interface SseDoubtChunk {
  id: string;
  stage: 'analyzing' | 'reasoning' | 'solution' | string;
  delta: string;
}

export interface StreamStageEvent {
  stage: number;
  status: string;
}

const STREAM_ENDPOINT = `${API_BASE_URL}/api/ai-hub/chat/stream`;

async function openStreamResponse(body: unknown): Promise<Response> {
  const headers = (): Record<string, string> => {
    const token = getActiveToken();
    return {
      'Content-Type': 'application/json',
      Accept: 'text/event-stream',
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
    };
  };
  let res = await fetch(STREAM_ENDPOINT, {
    method: 'POST',
    headers: headers(),
    body: JSON.stringify(body),
  });
  if (res.status === 401) {
    const refreshed = await refreshAccessToken();
    if (refreshed) {
      res = await fetch(STREAM_ENDPOINT, {
        method: 'POST',
        headers: headers(),
        body: JSON.stringify(body),
      });
    }
  }
  return res;
}

export async function streamDoubtSolution(
  payload: {
    query: string;
    subject: string;
    exam?: string;
    language?: string;
    mode?: 'socratic_hint' | 'step_by_step';
  },
  onChunk: (chunk: SseDoubtChunk) => void,
  onDone: () => void,
  onError: (err: string) => void
): Promise<void> {
  try {
    const res = await openStreamResponse(payload);

    if (!res.ok || !res.body) {
      const errBody = await res.text().catch(() => '');
      let detail = '';
      try {
        const parsed = JSON.parse(errBody);
        detail = parsed?.error?.message || parsed?.detail || '';
      } catch {
        detail = errBody.slice(0, 160);
      }
      throw new Error(detail || `Stream error: HTTP ${res.status}`);
    }

    const reader = res.body.getReader();
    const decoder = new TextDecoder();
    let buffer = '';
    let finished = false;

    while (true) {
      const { value, done } = await reader.read();
      if (done) break;
      buffer += decoder.decode(value, { stream: true });

      const lines = buffer.split('\n');
      buffer = lines.pop() || '';

      for (const line of lines) {
        const trimmed = line.trim();
        if (!trimmed.startsWith('data:')) continue;
        const dataStr = trimmed.slice(5).trim();
        if (dataStr === '[DONE]') {
          finished = true;
          break;
        }
        try {
          const parsed = JSON.parse(dataStr);
          if (parsed?.stage === 'error') {
            await reader.cancel().catch(() => {});
            onError(parsed.error || 'The AI solver could not generate a solution. Please try again.');
            return;
          }
          onChunk(parsed);
        } catch {
          // ignore malformed line
        }
      }
      if (finished) break;
    }
    onDone();
  } catch (err: any) {
    onError(err?.message || 'Failed to stream Socratic explanation');
  }
}

export async function streamDoubtSolver(
  payload: {
    studentId: string;
    prompt: string;
    subject: string;
    language?: string;
  },
  callbacks: {
    onStage: (st: StreamStageEvent) => void;
    onToken: (tk: { text: string }) => void;
    onDone: () => void;
  }
): Promise<void> {
  try {
    const res = await openStreamResponse(payload);

    if (!res.ok || !res.body) {
      throw new Error(`Stream error: HTTP ${res.status}`);
    }

    const reader = res.body.getReader();
    const decoder = new TextDecoder();
    let buffer = '';

    while (true) {
      const { value, done } = await reader.read();
      if (done) break;
      buffer += decoder.decode(value, { stream: true });

      const lines = buffer.split('\n');
      buffer = lines.pop() || '';

      for (const line of lines) {
        const trimmed = line.trim();
        if (!trimmed.startsWith('data:')) continue;
        const dataStr = trimmed.slice(5).trim();
        if (dataStr === '[DONE]') {
          callbacks.onDone();
          return;
        }
        try {
          const parsed = JSON.parse(dataStr);
          if (parsed.stage && parsed.status) {
            callbacks.onStage({ stage: Number(parsed.stage), status: parsed.status });
          }
          if (parsed.text) {
            callbacks.onToken({ text: parsed.text });
          } else if (parsed.delta) {
            callbacks.onToken({ text: parsed.delta });
          }
        } catch {
          // ignore malformed line
        }
      }
    }
    callbacks.onDone();
  } catch {
    callbacks.onDone();
  }
}
