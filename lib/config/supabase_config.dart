/// Public connection settings for the AIEnglish Supabase project.
///
/// Both values are meant to be public: the publishable key only allows what
/// Row Level Security rules allow. Secret keys never go into the app.
const supabaseUrl = 'https://ykujgdbnkhesqihiyyad.supabase.co';
const supabasePublishableKey = 'sb_publishable_kQScThtX9TNlOrYaC3XhIg_YFzcGVMC';

/// Google OAuth "Web application" client id (public, not a secret).
/// Set in plan 2, task 5; until then Google sign-in is not configured.
const String? googleWebClientId = null;
