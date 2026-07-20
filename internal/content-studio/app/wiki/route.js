// Growth records live in D1; repository markdown is not available at the edge.
export async function GET(request) {
  return Response.redirect(new URL("/growth", request.url), 302);
}
