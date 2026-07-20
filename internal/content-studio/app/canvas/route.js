// The standalone ideas canvas is retired: the swipe file now lives at /ideas
// (SQLite-backed, with a one-click import of the old localStorage boards).
export async function GET(request) {
  return new Response(null, {
    status: 302,
    headers: { Location: new URL("/ideas", request.url).toString() }
  });
}
