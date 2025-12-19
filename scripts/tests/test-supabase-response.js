// Script pour tester les réponses de l'API Supabase

async function testSupabaseAuth() {
  const email = 'test@example.com';
  const password = 'password123';
  
  try {
    // Test de la connexion
    console.log('Test de connexion...');
    const loginResponse = await fetch('http://localhost:8000/auth/v1/token?grant_type=password', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'apikey': 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.ewogICJyb2xlIjogImFub24iLAogICJpc3MiOiAic3VwYWJhc2UiLAogICJpYXQiOiAxNzQ0NjY4MDAwLAogICJleHAiOiAxOTAyNDM0NDAwCn0.KhwruW2Nf_zVFHIOS__aT52Zs2Fud1MPLjjnyuVphPU'
      },
      body: JSON.stringify({
        email,
        password
      })
    });
    
    // Afficher les en-têtes de la réponse
    console.log('Status:', loginResponse.status);
    console.log('Headers:', [...loginResponse.headers.entries()]);
    
    // Récupérer le texte brut de la réponse
    const rawText = await loginResponse.text();
    console.log('Raw response text:', rawText);
    
    // Essayer de parser le JSON
    try {
      const jsonData = JSON.parse(rawText);
      console.log('Parsed JSON:', jsonData);
    } catch (parseError) {
      console.error('JSON parse error:', parseError.message);
      // Analyser le texte caractère par caractère pour trouver le problème
      for (let i = 0; i < Math.min(rawText.length, 20); i++) {
        console.log(`Character at position ${i}: '${rawText[i]}' (charCode: ${rawText.charCodeAt(i)})`);
      }
    }
  } catch (error) {
    console.error('Fetch error:', error);
  }
}

testSupabaseAuth();
