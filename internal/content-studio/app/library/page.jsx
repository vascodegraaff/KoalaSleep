import { listBucket } from "@/lib/media";
import AssetLibraryClient from "./assets-client";

export const dynamic = "force-dynamic";

// The assets library lists Koala's own production assets. Most sections load
// client-side from existing APIs; source-ads has no listing endpoint, so the
// bucket is read server-side here.
export default async function AssetLibraryPage() {
  let sourceAds = [];
  try {
    sourceAds = await listBucket("source-ads");
  } catch {
    sourceAds = [];
  }
  return <AssetLibraryClient initialSourceAds={sourceAds} />;
}
