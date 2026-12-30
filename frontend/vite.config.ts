import react from '@vitejs/plugin-react'
import { defineConfig } from 'vite'

// 개발 서버(5173)가 /api 요청을 Spring(8081, 다른 곳은 API_TARGET)으로 넘김 → 브라우저에는 한 주소라 CORS·쿠키 문제가 없음
export default defineConfig({
  plugins: [react()],
  server: {
    port: 5173,
    proxy: {
      // changeOrigin false: 화면 주소(Host)를 그대로 넘겨야 소셜 로그인 뒤 5173으로 돌아옴 (문자열로만 쓰면 8081로 바뀜)
      '/api': { target: process.env.API_TARGET ?? 'http://localhost:8081', changeOrigin: false },
    },
  },
})
