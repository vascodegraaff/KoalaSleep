// The local Figma export is intentionally not bundled into the Worker.
// Keep the route usable from mobile by returning users to the main studio.
export async function GET(request) {
  return Response.redirect(new URL("/", request.url), 302);
}
