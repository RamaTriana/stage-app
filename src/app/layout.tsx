import './globals.css';
export const metadata = { title: 'STAGE', description: 'Student Training through AI Guidance and Evaluation' };
export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (<html lang="id"><body>{children}</body></html>);
}
