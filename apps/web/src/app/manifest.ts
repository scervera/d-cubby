import type { MetadataRoute } from 'next'

/** Web app manifest: name and icons used when D-cubby is installed or pinned. */
export default function manifest(): MetadataRoute.Manifest {
  return {
    name: 'D-cubby',
    short_name: 'D-cubby',
    description: 'Your organization’s digital asset library.',
    start_url: '/assets',
    display: 'standalone',
    background_color: '#2f2a27', // palette-ok: dark canvas token; manifests cannot read CSS variables
    theme_color: '#2f2a27', // palette-ok
    icons: [
      { src: '/brand/icon-192.png', sizes: '192x192', type: 'image/png' },
      { src: '/brand/icon-512.png', sizes: '512x512', type: 'image/png' },
    ],
  }
}
