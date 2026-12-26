package com.example.vault_web;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.HexFormat;

import org.springframework.security.crypto.password.PasswordEncoder;

/**
 * Matches the hashes made by 03_seed_data.sql: RAWTOHEX(STANDARD_HASH(password, 'SHA256')).
 * Unsalted SHA-256 is too weak for real passwords; a real system would use bcrypt or Argon2.
 */
public class Sha256PasswordEncoder implements PasswordEncoder {

	@Override
	public String encode(CharSequence password) {
		try {
			byte[] hash = MessageDigest.getInstance("SHA-256")
				.digest(password.toString().getBytes(StandardCharsets.UTF_8));
			return HexFormat.of().withUpperCase().formatHex(hash);
		}
		catch (NoSuchAlgorithmException ex) {
			throw new IllegalStateException(ex);
		}
	}

	@Override
	public boolean matches(CharSequence password, String storedHash) {
		return storedHash != null && MessageDigest.isEqual(encode(password).getBytes(StandardCharsets.US_ASCII),
				storedHash.getBytes(StandardCharsets.US_ASCII));
	}

}
