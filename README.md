# AfterSchool

A student study community for sharing textbook notes, homework questions, revision sheets and helpful resources.

## Features
- Email/password sign-up and sign-in with Supabase Auth
- First account automatically receives the admin role (database trigger + transaction lock)
- Student feed with subject filters, search and latest/popular sorting
- Image uploads to a private Supabase Storage bucket (JPG, PNG, WEBP, max 10MB)
- Likes, emoji reactions, comments, @username mentions, bookmarks and share links
- Responsive desktop and mobile layout

## Stack
- HTML, CSS and vanilla JavaScript
- Supabase Auth, Postgres, Row Level Security and Storage
- Vercel static deployment

## Supabase setup
1. Create a Supabase project in the Singapore region (ap-southeast-1).
2. Open SQL Editor and run all of supabase/schema.sql.
3. In Project Settings → API, copy the Project URL and the publishable key (sb_publishable_...). Never use a service-role/secret key in the browser.
4. Open the deployed site, enter those two values in the one-time setup screen, and connect.
5. In Authentication → URL Configuration, set the Site URL to your Vercel production URL and add preview URLs if needed.

## Admin account
The database trigger assigns admin to the first profile created, then student to every later account. The role is not editable by browser clients. Admin moderation UI can be added using this protected role in a later iteration.

## Run locally
Serve this folder with any static server (for example, python -m http.server 8000) and open http://localhost:8000.

## Safety and privacy
- Study-material images are stored in a private bucket and served using expiring signed URLs to authenticated users.
- Do not upload documents containing private student details, grades, contact information, or copyrighted material you do not have permission to share.
- The browser only uses the Supabase publishable key. Never expose the service-role key.
