/// Google sign-in is switched on by putting the OAuth *Web application* client ID here
/// (Google Cloud Console > Credentials). It is not a secret. Leave it empty to hide the button.
const kGoogleWebClientId = '';

bool get googleSignInEnabled => kGoogleWebClientId.isNotEmpty;