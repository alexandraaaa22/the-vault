package com.example.vault_web;

import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.GetMapping;

@Controller
public class AuctionController {

	private final AuctionRepository auctions;

	public AuctionController(AuctionRepository auctions) {
		this.auctions = auctions;
	}

	@GetMapping("/")
	public String openAuctions(Model model) {
		model.addAttribute("auctions", auctions.findOpen());
		return "auctions";
	}

}
