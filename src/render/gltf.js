import * as THREE from 'three/webgpu';

/**
 * GLTFLoader for the game's GLBs. Outside Chromium (Safari, Firefox) the embedded WebP textures are
 * decoded through <img> instead of fetch(blob:) + createImageBitmap, which can fail there and leave
 * every model untextured.
 */
export async function makeGLTFLoader() {
  const { GLTFLoader } = await import('three/addons/loaders/GLTFLoader.js');
  const loader = new GLTFLoader();
  if (typeof navigator !== 'undefined' && !navigator.userAgentData) {
    loader.register((parser) => {
      parser.textureLoader = new THREE.TextureLoader(parser.options.manager);
      return { name: 'img-textures' };
    });
  }
  return loader;
}
