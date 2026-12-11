import { defineConfig } from "vite";
import vue from "@vitejs/plugin-vue";
import path from "path";
import { NodeModulesPolyfillPlugin } from "@esbuild-plugins/node-modules-polyfill";
import { NodeGlobalsPolyfillPlugin } from "@esbuild-plugins/node-globals-polyfill";
import tailwindcss from '@tailwindcss/vite'

export default defineConfig(({ mode }) => ({
  define:
    mode === 'production'
      ? {
          // Caddy templates replaces these at serve-time (production only).
          // Use very-unique custom delimiters to avoid collisions with:
          // - Go templates default `{{ ... }}` sequences in minified bundles
          // - JS libs that embed `<% ... %>`-style templates (lodash/underscore, etc.)
          'import.meta.env.VITE_AXIOS_BASE_URL': JSON.stringify('___CADDY_TEMPLATE_START___ env "VITE_AXIOS_BASE_URL" ___CADDY_TEMPLATE_END___'),
          'process.env.VITE_AXIOS_BASE_URL': JSON.stringify('___CADDY_TEMPLATE_START___ env "VITE_AXIOS_BASE_URL" ___CADDY_TEMPLATE_END___'),
          'import.meta.env.VITE_FRONTEND_TILE_URL': JSON.stringify('___CADDY_TEMPLATE_START___ env "VITE_FRONTEND_TILE_URL" ___CADDY_TEMPLATE_END___'),
          'process.env.VITE_FRONTEND_TILE_URL': JSON.stringify('___CADDY_TEMPLATE_START___ env "VITE_FRONTEND_TILE_URL" ___CADDY_TEMPLATE_END___'),
        }
      : {},
  plugins: [
    tailwindcss(),
    vue(),
    NodeGlobalsPolyfillPlugin({
      process: true,
      buffer: true,
    }),
  ],
  server: {
    port: Number(process.env.VITE_PORT) || 8080,
    strictPort: true,
    host: true,
    // Bind mounts from macOS into podman/docker VMs don't deliver file-change
    // events, so containers opt into polling to pick up edits.
    watch: process.env.VITE_USE_POLLING ? { usePolling: true, interval: 300 } : undefined,
    allowedHosts: [
      "https://gwells-frontend-26e83e-prod.apps.silver.devops.gov.bc.ca",
      "https://gwells-backend-26e83e-prod.apps.silver.devops.gov.bc.ca",
      "localhost",
      "https://maps.gov.bc.ca/arcserver/rest/services/Province/roads_wm/MapServer/tile/*",
      "https://gwells.apps.silver.devops.gov.bc.ca/gwells/tiles/*",
    ],
    cors: {
      origin: [
        "https://gwells-frontend-26e83e-prod.apps.silver.devops.gov.bc.ca",
        "https://gwells-frontend-26e83e-dev.apps.silver.devops.gov.bc.ca",
        "https://gwells-backend-26e83e-prod.apps.silver.devops.gov.bc.ca",
        "https://gwells-staging.apps.silver.devops.gov.bc.ca",
        "https://gwells.apps.silver.devops.gov.bc.ca",
        "https://maps.gov.bc.ca",
      ],
      credentials: true,
    },
  },
  preview: {
    port: Number(process.env.VITE_PORT) || 8080,
    strictPort: true,
    host: true,
    allowedHosts: [
      "https://gwells-frontend-26e83e-prod.apps.silver.devops.gov.bc.ca",
      "https://gwells-backend-26e83e-prod.apps.silver.devops.gov.bc.ca",
      "localhost",
      "https://maps.gov.bc.ca/arcserver/rest/services/Province/roads_wm/MapServer/tile/*",
      "https://gwells.apps.silver.devops.gov.bc.ca/gwells/tiles/*",
    ],
    cors: {
      origin: [
        "https://gwells-frontend-26e83e-prod.apps.silver.devops.gov.bc.ca",
        "https://gwells-frontend-26e83e-dev.apps.silver.devops.gov.bc.ca",
        "https://gwells-backend-26e83e-prod.apps.silver.devops.gov.bc.ca",
        "https://gwells-staging.apps.silver.devops.gov.bc.ca",
        "https://gwells.apps.silver.devops.gov.bc.ca",
        "https://maps.gov.bc.ca",
      ],
      credentials: true,
    },
  },
  resolve: {
    alias: {
      "@": path.resolve(__dirname, "src"),
      // Left in case need to install vue/compat again
      // "vue": "@vue/compat",
      util: "rollup-plugin-node-polyfills/polyfills/util",
      buffer: "rollup-plugin-node-polyfills/polyfills/buffer-es6",
      events: "rollup-plugin-node-polyfills/polyfills/events",
      process: "rollup-plugin-node-polyfills/polyfills/process-es6",
      stream: "rollup-plugin-node-polyfills/polyfills/stream",
      string_decoder: "rollup-plugin-node-polyfills/polyfills/string-decoder",
    },
    extensions: [".mjs", ".js", ".ts", ".jsx", ".tsx", ".json", ".vue"],
  },
  css: {
    preprocessorOptions: {
      scss: {
        // If you need any global SCSS variables or imports
        // additionalData: `@import "./src/common/variables.scss";`
      },
    },
  },
  optimizeDeps: {
    esbuildOptions: {
      plugins: [NodeModulesPolyfillPlugin()],
    },
  },
}));
