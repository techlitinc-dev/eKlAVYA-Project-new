import hashlib
import logging
from datetime import datetime, timezone
from typing import Dict, List, Optional
from models.diagnostic_test_models import (
    DiagnosticTest,
    TestMetadata,
    Section,
    Question,
    ExamType,
    TestStatus,
    QuestionType,
    Difficulty,
)

logger = logging.getLogger(__name__)

SAMPLE_DIAGNOSTIC_BANK = {
    "Physics": [
        (
            "A block of mass m slides down an inclined plane of angle \\theta with constant velocity. What is the coefficient of kinetic friction \\mu_k between the block and the incline?",
            {"A": "\\tan\\theta", "B": "\\sin\\theta", "C": "\\cos\\theta", "D": "\\cot\\theta"},
            "A",
            "Kinematics & Dynamics",
            "Section A - Physics"
        ),
        (
            "In an adiabatic process for an ideal gas with ratio of specific heats \\gamma, which relation correctly describes the state of the system during expansion?",
            {"A": "P V^\\gamma = \\text{constant}", "B": "P V = \\text{constant}", "C": "T V^\\gamma = \\text{constant}", "D": "P / T = \\text{constant}"},
            "A",
            "Thermodynamics & Heat",
            "Section A - Physics"
        ),
        (
            "Two point charges +q and -q are placed at a distance 2a. What is the electric potential at the midpoint of the line joining them?",
            {"A": "0\\text{ V}", "B": "\\frac{q}{4\\pi \\epsilon_0 a}", "C": "-\\frac{q}{4\\pi \\epsilon_0 a}", "D": "\\frac{q}{2\\pi \\epsilon_0 a^2}"},
            "A",
            "Electrostatics & Current Electricity",
            "Section A - Physics"
        ),
        (
            "What is the de Broglie wavelength \\lambda of an electron accelerated from rest through an electric potential difference of V volts?",
            {"A": "\\lambda = \\frac{12.27}{\\sqrt{V}}\\text{ \\AA}", "B": "\\lambda = \\frac{1.227}{V}\\text{ \\AA}", "C": "\\lambda = \\frac{122.7}{\\sqrt{V}}\\text{ \\AA}", "D": "\\lambda = 0.1227\\sqrt{V}\\text{ \\AA}"},
            "A",
            "Modern Physics & Quantum Theory",
            "Section A - Physics"
        ),
        (
            "A monochromatic ray of light enters a glass prism of refracting angle A with angle of minimum deviation \\delta_m. The refractive index \\mu is given by:",
            {"A": "\\mu = \\frac{\\sin((A + \\delta_m)/2)}{\\sin(A/2)}", "B": "\\mu = \\frac{\\cos((A + \\delta_m)/2)}{\\cos(A/2)}", "C": "\\mu = \\frac{\\sin(A/2)}{\\sin((A + \\delta_m)/2)}", "D": "\\mu = \\tan(A/2)"},
            "A",
            "Optics & Wave Optics",
            "Section A - Physics"
        ),
    ],
    "Chemistry": [
        (
            "Which of the following electronic orbitals has zero radial nodes and exactly one angular node?",
            {"A": "2p orbital", "B": "1s orbital", "C": "3s orbital", "D": "3d orbital"},
            "A",
            "Atomic Structure & Periodic Table",
            "Section B - Chemistry"
        ),
        (
            "According to the VSEPR (Valence Shell Electron Pair Repulsion) theory, what is the spatial molecular geometry of the SF_4 molecule?",
            {"A": "See-saw", "B": "Tetrahedral", "C": "Square planar", "D": "Trigonal bipyramidal"},
            "A",
            "Chemical Bonding & Molecular Structure",
            "Section B - Chemistry"
        ),
        (
            "For a chemical reaction 2A \\rightarrow B following second-order kinetics, the half-life t_{1/2} is proportional to which expression?",
            {"A": "\\frac{1}{[A]_0}", "B": "[A]_0", "C": "\\ln[A]_0", "D": "\\text{Independent of }[A]_0"},
            "A",
            "Chemical Kinetics & Equilibrium",
            "Section B - Chemistry"
        ),
        (
            "In an S_N2 nucleophilic substitution reaction occurring at an asymmetric sp^3 carbon center, which stereochemical outcome is observed?",
            {"A": "Complete inversion of configuration (Walden inversion)", "B": "Complete retention of configuration", "C": "Complete racemization", "D": "Partial retention with 50% inversion"},
            "A",
            "Organic Reaction Mechanisms",
            "Section B - Chemistry"
        ),
        (
            "What is the correct IUPAC nomenclature for the coordination complex compound [Co(NH_3)_5Cl]Cl_2?",
            {"A": "Pentaamminechlorocobalt(III) chloride", "B": "Chloropentaamminecobalt(II) chloride", "C": "Pentaamminechloridocobalt(II) chloride", "D": "Cobalt(III) pentaammine dichloride"},
            "A",
            "Coordination Compounds",
            "Section B - Chemistry"
        ),
    ],
    "Mathematics": [
        (
            "Evaluate the fundamental trigonometric limit: \\lim_{x \\to 0} \\frac{\\sin(3x)}{2x}.",
            {"A": "\\frac{3}{2}", "B": "\\frac{2}{3}", "C": "1", "D": "0"},
            "A",
            "Limits, Continuity & Differentiability",
            "Section C - Mathematics"
        ),
        (
            "What is the exact value of the definite integral \\int_{0}^{1} x e^x dx?",
            {"A": "1", "B": "e - 1", "C": "e", "D": "2"},
            "A",
            "Definite Integrals & Applications",
            "Section C - Mathematics"
        ),
        (
            "What is the eccentricity e of the hyperbola with standard equation \\frac{x^2}{16} - \\frac{y^2}{9} = 1?",
            {"A": "\\frac{5}{4}", "B": "\\frac{4}{5}", "C": "\\frac{5}{3}", "D": "\\frac{4}{3}"},
            "A",
            "Coordinate Geometry & Conic Sections",
            "Section C - Mathematics"
        ),
        (
            "If A is an invertible square matrix of order 3 and \\det(A) = 4, what is the value of \\det(2A)?",
            {"A": "32", "B": "8", "C": "16", "D": "64"},
            "A",
            "Matrices & Determinants",
            "Section C - Mathematics"
        ),
        (
            "Find the angle \\theta between two three-dimensional unit vectors \\vec{a} and \\vec{b} given that |\\vec{a} + \\vec{b}| = \\sqrt{3}.",
            {"A": "\\frac{\\pi}{3} \\text{ (60 degrees)}", "B": "\\frac{\\pi}{4} \\text{ (45 degrees)}", "C": "\\frac{\\pi}{2} \\text{ (90 degrees)}", "D": "\\frac{\\pi}{6} \\text{ (30 degrees)}"},
            "A",
            "Vectors & 3D Geometry",
            "Section C - Mathematics"
        ),
    ],
    "Biology": [
        (
            "Which organelle in eukaryotic cells is responsible for cellular respiration and ATP generation?",
            {"A": "Mitochondria", "B": "Golgi apparatus", "C": "Endoplasmic reticulum", "D": "Ribosome"},
            "A",
            "Cell Biology & Genetics",
            "Section C - Biology"
        ),
        (
            "During the light-dependent reactions of photosynthesis, what is the primary source of electrons for Photosystem II?",
            {"A": "Water (H_2O)", "B": "Carbon dioxide (CO_2)", "C": "Glucose", "D": "NADPH"},
            "A",
            "Plant Physiology",
            "Section C - Biology"
        ),
        (
            "Which endocrine hormone regulates basal metabolic rate in human physiology?",
            {"A": "Thyroxine (T4)", "B": "Insulin", "C": "Glucagon", "D": "Adrenaline"},
            "A",
            "Human Physiology",
            "Section C - Biology"
        ),
        (
            "What type of ecological interaction is exemplified by mycorrhizal association between fungi and plant roots?",
            {"A": "Mutualism", "B": "Commensalism", "C": "Parasitism", "D": "Amensalism"},
            "A",
            "Ecology & Environment",
            "Section C - Biology"
        ),
        (
            "In recombinant DNA technology, which enzyme is utilized to join DNA fragments by forming phosphodiester bonds?",
            {"A": "DNA Ligase", "B": "Restriction Endonuclease", "C": "DNA Polymerase", "D": "Reverse Transcriptase"},
            "A",
            "Biotechnology & Applications",
            "Section C - Biology"
        ),
    ]
}

def _rotate_options(
    options: Dict[str, str],
    correct_key: str,
    seed_text: str,
) -> tuple:
    """
    GAP-012: deterministically rotate options so correct keys are distributed
    across A-D instead of uniformly "A". The rotation offset is seeded by the
    question text (stable across re-assemblies, independent of test/question
    ids), so any fallback re-assembly produces the identical layout that was
    persisted for the student.

    Returns (rotated_options, new_correct_key).
    """
    keys = list(options.keys())
    if correct_key not in options:
        raise ValueError(f"Correct key {correct_key!r} is not among the option keys")
    if len(keys) < 2:
        raise ValueError("A question needs at least two options")
    digest = hashlib.sha256(seed_text.encode("utf-8")).digest()
    offset = digest[0] % len(keys)
    correct_index = keys.index(correct_key)
    new_index = (correct_index + offset) % len(keys)
    rotated_values = [options[k] for k in keys]
    rotated_values.insert(new_index, rotated_values.pop(correct_index))
    rotated = {keys[i]: rotated_values[i] for i in range(len(keys))}
    return rotated, keys[new_index]


def assemble_diagnostic_test(
    test_id: str,
    student_id: str,
    exam_type: str = "JEE_MAIN",
    duration_minutes: int = 180
) -> DiagnosticTest:
    """
    Assembles a complete, authentic, valid DiagnosticTest with standardized sections
    and questions for JEE Main, JEE Advanced, MHT-CET or NEET examinations.

    GAP-012: option order is deterministically rotated per question (no
    uniform-key defect), assembly validates content quality (duplicates,
    option integrity), and all totals derive from the assembled sections.
    """
    raw_exam = (exam_type or "").upper()
    is_neet = "NEET" in raw_exam
    is_advanced = "ADVANCED" in raw_exam
    is_mht = "MHT" in raw_exam or "CET" in raw_exam
    subjects = ["Physics", "Chemistry", "Biology"] if is_neet else ["Physics", "Chemistry", "Mathematics"]

    if is_neet:
        meta_exam = ExamType.NEET
    elif is_advanced:
        meta_exam = ExamType.JEE_ADVANCED
    elif is_mht:
        meta_exam = ExamType.MHT_CET
    else:
        meta_exam = ExamType.JEE_MAIN

    # Per-question marking by exam family.
    q_marks = 4
    q_negative = -1
    if is_mht:
        q_marks, q_negative = 2, 0  # MHT-CET has no negative marking

    sections: List[Section] = []
    q_num = 1
    total_test_marks = 0
    seen_texts = set()

    for subj in subjects:
        bank_items = SAMPLE_DIAGNOSTIC_BANK.get(subj, SAMPLE_DIAGNOSTIC_BANK["Physics"])
        sec_questions: List[Question] = []
        sec_marks = 0

        for text, opts, correct_opt, topic, sec_name in bank_items:
            if text in seen_texts:
                raise ValueError(f"Duplicate question in diagnostic bank: {text[:60]}")
            seen_texts.add(text)
            rotated_opts, rotated_key = _rotate_options(opts, correct_opt, seed_text=text)
            q = Question(
                question_id=f"{test_id}_q{q_num:03d}",
                question_number=q_num,
                question_text=text,
                options=rotated_opts,
                correct_answer=rotated_key,
                question_type=QuestionType.SINGLE_CORRECT,
                marks=q_marks,
                negative_marks=q_negative,
                difficulty=Difficulty.MEDIUM,
                topic=topic,
                subject=subj,
            )
            sec_questions.append(q)
            sec_marks += q_marks
            q_num += 1

        sec = Section(
            section_name=f"Section {subj[0]} - {subj}",
            subject=subj,
            questions=sec_questions,
            total_marks=sec_marks,
            duration_minutes=60,
            instructions=f"Attempt all questions in {subj}. Each correct response carries +{q_marks} marks"
                          + (f", incorrect carries {q_negative} mark." if q_negative else ", there is no negative marking."),
        )
        sections.append(sec)
        total_test_marks += sec_marks

    meta = TestMetadata(
        test_id=test_id,
        exam_type=meta_exam,
        student_id=student_id,
        generation_date=datetime.now(timezone.utc),
        start_date=None,
        submission_date=None,
        status=TestStatus.PENDING,
    )

    return DiagnosticTest(
        test_id=test_id,
        metadata=meta,
        instructions="Read all instructions carefully before starting the examination. This diagnostic test evaluates your foundational mastery across core subjects."
                     + f" Marking scheme: +{q_marks} for correct answers"
                     + (f", {q_negative} for incorrect answers." if q_negative else ", no negative marking."),
        sections=sections,
        total_marks=total_test_marks,
        duration_minutes=duration_minutes,
    )
