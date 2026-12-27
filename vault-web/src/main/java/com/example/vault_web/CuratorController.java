package com.example.vault_web;

import java.math.BigDecimal;
import java.nio.charset.StandardCharsets;
import java.time.Year;

import com.example.vault_web.CuratorRepository.ListingRejectedException;

import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

/**
 * The curator's page. {@link SecurityConfig} lets only curators open it or post to it. The
 * curator is always the logged-in user, never a value from the request.
 */
@Controller
public class CuratorController {

	private static final int MAX_DAYS = 90;

	/** What was typed, shown again after a mistake. */
	public record WorkForm(String title, String artist, String year, String estimate) {
	}

	/** What was typed, shown again after a mistake. */
	public record AuctionForm(long artwork, String price, String days) {
	}

	private final CuratorRepository curators;

	private final RoleRepository roles;

	public CuratorController(CuratorRepository curators, RoleRepository roles) {
		this.curators = curators;
		this.roles = roles;
	}

	@GetMapping("/curator")
	public String curator(Model model) {
		model.addAttribute("works", roles.catalogue());
		model.addAttribute("freeWorks", curators.freeWorks());
		return "curator";
	}

	@PostMapping("/curator/works")
	public String addWork(@AuthenticationPrincipal VaultUser user, @RequestParam String title,
			@RequestParam String artist, @RequestParam(defaultValue = "") String year, @RequestParam String estimate,
			RedirectAttributes redirect) {
		try {
			curators.addWork(user.getUsername(), text(title, "title", 150), text(artist, "artist", 100), year(year),
					amount(estimate));
			redirect.addFlashAttribute("done", "The work was added. You can now put it up for auction.");
		}
		catch (ListingRejectedException ex) {
			redirect.addFlashAttribute("error", ex.getMessage());
			redirect.addFlashAttribute("workForm", new WorkForm(title, artist, year, estimate));
		}
		return "redirect:/curator";
	}

	@PostMapping("/curator/auctions")
	public String putUp(@AuthenticationPrincipal VaultUser user, @RequestParam long artwork,
			@RequestParam String price, @RequestParam String days, RedirectAttributes redirect) {
		try {
			curators.putUp(user.getUsername(), artwork, amount(price), days(days));
			redirect.addFlashAttribute("done", "The work is now open for bidding.");
		}
		catch (ListingRejectedException ex) {
			redirect.addFlashAttribute("error", ex.getMessage());
			redirect.addFlashAttribute("auctionForm", new AuctionForm(artwork, price, days));
		}
		return "redirect:/curator";
	}

	/** Oracle counts the length of these columns in bytes. */
	private static String text(String value, String name, int maxBytes) {
		String text = value.strip();
		if (text.isEmpty() || text.getBytes(StandardCharsets.UTF_8).length > maxBytes) {
			throw new ListingRejectedException("Enter the " + name + ", at most " + maxBytes + " characters.");
		}
		return text;
	}

	private static Integer year(String value) {
		String year = value.strip();
		if (year.isEmpty()) {
			return null;
		}
		if (!year.matches("[0-9]{1,4}") || Integer.parseInt(year) < 1 || Integer.parseInt(year) > Year.now().getValue()) {
			throw new ListingRejectedException("Enter the year as a number, not in the future, or leave it empty.");
		}
		return Integer.valueOf(year);
	}

	private static BigDecimal amount(String value) {
		return Amounts.parse(value).filter(a -> a.signum() > 0)
			.orElseThrow(() -> new ListingRejectedException("Enter the amount as a number, for example 25,000,000."));
	}

	private static int days(String value) {
		String days = value.strip();
		if (!days.matches("[0-9]{1,2}") || Integer.parseInt(days) < 1 || Integer.parseInt(days) > MAX_DAYS) {
			throw new ListingRejectedException("The auction must last between 1 and " + MAX_DAYS + " days.");
		}
		return Integer.parseInt(days);
	}

}
