# cypher1

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Detalles de Criptografía

Esta aplicación utiliza varios mecanismos de criptografía para asegurar la información del usuario.

### 1. Encriptación Simétrica (AES)

Se utiliza para encriptar y desencriptar texto usando una única clave compartida.

- **Algoritmo:** AES (Advanced Encryption Standard) en modo CBC (Cipher Block Chaining).
- **Librería:** `encrypt: ^5.0.3`
- **Generación de la Clave:**
  - Para cada **nueva encriptación** que se realiza en la pantalla principal, se genera una nueva clave de 32 bytes (`Key.fromLength(32)`) y un nuevo Vector de Inicialización (IV) de 16 bytes (`IV.fromLength(16)`).
  - **Importante:** Cuando un texto se guarda, la clave y el IV específicos que se usaron para esa encriptación **se guardan junto con el texto cifrado**. Esto permite que los datos puedan ser desencriptados en futuras sesiones, incluso después de reiniciar la aplicación.

- **Proceso de Encriptación (`_encryptSymmetric`):**
  1. Se toma el texto plano del campo de texto.
  2. Se utiliza la instancia `_symmetricEncrypter` con el método `encrypt()`, pasando el texto y el IV.
  3. El resultado es un objeto `Encrypted` que se convierte a una cadena en formato **Base64** para su visualización y almacenamiento.

- **Proceso de Desencriptación (`_decryptSymmetric`):**
  1. Se obtiene el "paquete" de datos guardado (texto cifrado, clave e IV).
  2. Se crea una nueva instancia del encriptador AES al momento, usando la clave y el IV de ese paquete.
  3. Se toma la cadena en formato Base64 del texto cifrado.
  4. Se convierte de nuevo a un objeto `Encrypted` usando `Encrypted.fromBase64()`.
  5. Se utiliza el método `decrypt()` con el encriptador recién creado para obtener el texto plano original.

### 2. Encriptación Asimétrica (RSA)

Utiliza un par de claves (pública y privada) para la encriptación y desencriptación. El texto encriptado con la clave pública solo puede ser desencriptado con la clave privada correspondiente.

- **Algoritmo:** RSA con el esquema de padding OAEP.
- **Librerías:** `encrypt: ^5.0.3` y `pointycastle: ^3.7.4`.
- **Generación del Par de Claves:**
  - Se genera un par de claves RSA de 2048 bits al iniciar la aplicación utilizando la función auxiliar `generateRsaKeyPair()`.
  - La clave pública (`_publicKey`) y la clave privada (`_privateKey`) se mantienen en memoria durante la sesión de la app y se regeneran con cada reinicio. La encriptación asimétrica se usa como una operación de sesión y no se guarda.

- **Proceso de Encriptación (`_encryptAsymmetric`):**
  1. Se toma el texto plano.
  2. Se utiliza la instancia `_asymmetricEncrypter` para llamar al método `encrypt()`.
  3. El resultado se convierte a una cadena en formato **Base64**.

- **Proceso de Desencriptación (`_decryptAsymmetric`):**
  1. Se toma la cadena en Base64.
  2. Se convierte a un objeto `Encrypted`.
  3. Se llama al método `decrypt()` en la misma instancia del encriptador para realizar la desencriptación.

### 3. Hashing (SHA-256)

El hashing es un proceso de un solo sentido que convierte una entrada de cualquier tamaño en una cadena de tamaño fijo. No es encriptación y no se puede revertir.

- **Algoritmo:** SHA-256 (Secure Hash Algorithm 256-bit).
- **Librería:** `crypto: ^3.0.3`.
- **Proceso (`_hash`):**
  1. El texto de entrada se convierte a un arreglo de bytes en formato UTF-8.
  2. La función `sha256.convert()` se aplica a los bytes para producir un `Digest`.
  3. El `Digest` se convierte a su representación en cadena de texto hexadecimal.

### 4. Almacenamiento Seguro y Autenticación

- **Autenticación:** Se utiliza la autenticación biométrica (huella dactilar) a través del paquete `local_auth`. La app solicita la huella una única vez al iniciarse. Si la autenticación es exitosa, la app se "desbloquea".
- **Almacenamiento:** Los textos encriptados se guardan en el almacenamiento seguro del dispositivo utilizando `flutter_secure_storage`. Para permitir la desencriptación entre sesiones, la aplicación no solo guarda el texto cifrado, sino un "paquete" de datos que incluye:
  - El texto cifrado (en formato Base64).
  - La clave simétrica AES utilizada (en formato Base64).
  - El Vector de Inicialización (IV) utilizado (en formato Base64).
- Estos paquetes se almacenan como una lista de objetos dentro de una cadena JSON.
- **Visualización de Claves:** En la pantalla de textos guardados, se ha añadido un botón "Show Key" para cada entrada, que permite al usuario ver la clave y el IV específicos asociados a ese texto encriptado.
