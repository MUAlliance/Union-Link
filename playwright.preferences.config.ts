import { defineConfig } from "@playwright/test";
import base from "./playwright.openapi.config";

export default defineConfig(base, { testMatch: "theme.spec.ts", outputDir: ".local/preferences-browser-results" });
