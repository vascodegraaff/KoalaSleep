import { readExpertLibrary } from "@/lib/expert-library";
import ExpertLibraryClient from "./library-client";

export default function ExpertLibraryPage() {
  return <ExpertLibraryClient initialLibrary={readExpertLibrary()} />;
}
