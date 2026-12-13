import { defineConfig } from "vite"
import elm from "vite-plugin-elm"
import { VitePWA } from "vite-plugin-pwa"

export default defineConfig(({ mode }) => ({
  base: "./",
  plugins: [
    elm({
      debug: mode !== "production",
      optimize: mode === "production",
    }),
    VitePWA({
      registerType: "autoUpdate",
      injectRegister: "inline",
      manifest: {
        short_name: "Book Buddy",
        name: "Book Buddy",
        description:
          "Find books with readers who like the same books as you",
        icons: [],
        start_url: "./",
        display: "browser",
        background_color: "#ffffff",
        theme_color: "#000000",
      },
      workbox: {
        globPatterns: ["**/*.{js,css,html}"],
        // The book data is large, so do not precache it
        globIgnores: ["data/**"],
      },
    }),
  ],
  build: {
    outDir: "dist/",
    emptyOutDir: true,
  },
}))
