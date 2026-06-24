import "./globals.css";

export const metadata = {
  title: "Koala Content Studio",
  description: "Internal content research and recreation canvas for Koala Sleep."
};

export default function RootLayout({ children }) {
  return (
    <html lang="en">
      <body>{children}</body>
    </html>
  );
}
