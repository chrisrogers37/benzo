import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'
import { renderMetadata } from './src/design/renderMetadata.js'

export default defineConfig({
  plugins: [
    react(),
    {
      name: 'benzo-design-metadata',
      transformIndexHtml: html => renderMetadata(html),
    },
  ],
})
