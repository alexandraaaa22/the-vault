package com.example.vault_web;

import java.math.BigDecimal;
import java.time.LocalDateTime;

import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.server.ResponseStatusException;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

@Controller
public class BidController {

	/** {@code name} is null unless an administrator is looking. */
	public record BidLine(long number, String name, boolean mine, BigDecimal amount, LocalDateTime bidTime) {
	}

	private final BidRepository bids;

	public BidController(BidRepository bids) {
		this.bids = bids;
	}

	@GetMapping("/auctions/{id}")
	public String auction(@PathVariable long id, @AuthenticationPrincipal VaultUser user, Model model) {
		model.addAttribute("auction", bids.findAuction(id)
			.orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND)));
		model.addAttribute("bids", bids.findBids(id).stream()
			.map(b -> new BidLine(b.bidderId(), user.isAdmin() ? b.bidder() : null, b.bidderId() == user.getId(),
					b.amount(), b.bidTime()))
			.toList());
		return "auction";
	}

	/** The bidder is always the logged-in user, never a value from the request. */
	@PostMapping("/auctions/{id}/bids")
	public String placeBid(@PathVariable long id, @AuthenticationPrincipal VaultUser user, @RequestParam String amount,
			RedirectAttributes redirect) {
		try {
			bids.placeBid(id, user.getUsername(), parse(amount));
			redirect.addFlashAttribute("placed", true);
		}
		catch (BidRepository.BidRejectedException ex) {
			redirect.addFlashAttribute("error", ex.getMessage());
			redirect.addFlashAttribute("amount", amount);
		}
		redirect.addAttribute("id", id);
		return "redirect:/auctions/{id}";
	}

	/** Accepts 25000000 and 25,000,000.50; the limits match the NUMBER(12,2) column. */
	private static BigDecimal parse(String amount) {
		String digits = amount.replaceAll("[,\\s]", "");
		if (!digits.matches("[0-9]{1,10}(\\.[0-9]{1,2})?")) {
			throw new BidRepository.BidRejectedException("Enter the amount as a number, for example 25,000,000.");
		}
		return new BigDecimal(digits);
	}

}
