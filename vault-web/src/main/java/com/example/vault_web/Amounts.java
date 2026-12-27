package com.example.vault_web;

import java.math.BigDecimal;
import java.util.Optional;

/** Reads amounts of money typed by users. */
final class Amounts {

	private Amounts() {
	}

	/** Accepts 25000000 and 25,000,000.50; the limits match the NUMBER(12,2) columns. */
	static Optional<BigDecimal> parse(String amount) {
		String digits = amount.replaceAll("[,\\s]", "");
		return digits.matches("[0-9]{1,10}(\\.[0-9]{1,2})?") ? Optional.of(new BigDecimal(digits)) : Optional.empty();
	}

}
