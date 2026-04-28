import fs from "fs";
import path from "path";
import { fileURLToPath } from "url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));

// Load .env.local
const envPath = path.join(__dirname, "../.env.local");
const envContent = fs.readFileSync(envPath, "utf-8");
const env = {};
envContent.split("\n").forEach((line) => {
  const [key, value] = line.split("=");
  if (key && value) {
    env[key.trim()] = value.trim();
  }
});

const { NEXT_PUBLIC_SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY } = env;

if (!NEXT_PUBLIC_SUPABASE_URL || !SUPABASE_SERVICE_ROLE_KEY) {
  console.error("Missing Supabase credentials");
  process.exit(1);
}

const supabaseUrl = NEXT_PUBLIC_SUPABASE_URL;
const serviceRoleKey = SUPABASE_SERVICE_ROLE_KEY;

// Import dynamically
const { createClient } = await import("@supabase/supabase-js");

const supabase = createClient(supabaseUrl, serviceRoleKey, {
  auth: { persistSession: false, autoRefreshToken: false },
});

async function makeUserSuperuser() {
  try {
    // Get the user by email
    const { data: { users }, error: usersError } = await supabase.auth.admin.listUsers();

    if (usersError) {
      console.error("Error listing users:", usersError.message);
      return;
    }

    const user = users.find((u) => u.email === "tmcstay@gmail.com");

    if (!user) {
      console.error("User not found with email tmcstay@gmail.com");
      console.log("Available users:", users.map((u) => u.email));
      return;
    }

    console.log(`Found user: ${user.email} (${user.id})`);

    // Update their profile to superuser
    const { error: updateError } = await supabase.from("profiles").update({ role: "superuser" }).eq("id", user.id);

    if (updateError) {
      console.error("Error updating profile:", updateError.message);
    } else {
      console.log("✓ User updated to superuser role");
    }
  } catch (err) {
    console.error("Error:", err.message);
  }
}

makeUserSuperuser();
